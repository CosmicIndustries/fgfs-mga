"""FlightGear 2D panel XML discovery and PSIR import.

Supports modern <instrument include="..."> declarations and legacy named
instrument declarations with <path>. This is an importer, not a renderer:
unknown source definitions are retained as opaque PSIR component metadata.
"""
from pathlib import Path
import os
import xml.etree.ElementTree as ET

PANEL_SEARCH_LIMIT = 6000
DEFAULT_PANEL_WIDTH = 1024
DEFAULT_PANEL_HEIGHT = 768
DEFAULT_INSTRUMENT_SIZE = 120


def _tag(element):
    return element.tag.rsplit("}", 1)[-1].lower()


def _child_text(element, name, default=""):
    for child in list(element):
        if _tag(child) == name.lower():
            return (child.text or "").strip()
    return default


def _float_text(element, name, default=None):
    value = _child_text(element, name, "")
    if not value:
        return default
    try:
        return float(value)
    except (TypeError, ValueError):
        return default


def _parse_xml(path):
    try:
        return ET.parse(path).getroot()
    except (ET.ParseError, OSError, PermissionError, ValueError):
        return None


def _fg_roots(aircraft_dir: Path):
    roots = []
    for value in (
        os.environ.get("FG_ROOT"),
        "/usr/share/games/flightgear",
        "/usr/share/flightgear",
        str(aircraft_dir.parent),
        str(aircraft_dir.parent.parent),
    ):
        if value:
            p = Path(value).expanduser()
            if p.is_dir() and p.resolve() not in roots:
                roots.append(p.resolve())
    return roots


def _resolve_reference(reference: str, panel_dir: Path, aircraft_dir: Path):
    if not reference:
        return None
    ref = reference.strip()
    candidate = Path(ref).expanduser()
    probes = []
    if candidate.is_absolute():
        probes.append(candidate)
        # FlightGear XML commonly uses root-relative references such as
        # /Aircraft/Instruments/fps.xml; these are not host filesystem paths.
        for fg_root in _fg_roots(aircraft_dir):
            probes.append(fg_root / str(candidate).lstrip("/"))
    else:
        probes.extend([
            panel_dir / candidate,
            aircraft_dir / candidate,
        ])
        # FlightGear data-root references often begin with Aircraft/<aircraft>/...
        for fg_root in _fg_roots(aircraft_dir):
            probes.append(fg_root / candidate)
            parts = candidate.parts
            if len(parts) >= 2 and parts[0].lower() == "aircraft":
                probes.append(fg_root / Path(*parts))
    for probe in probes:
        try:
            resolved = probe.resolve()
            if resolved.is_file():
                return resolved
        except (OSError, RuntimeError):
            continue
    return None


def _declared_panel_paths(aircraft_dir: Path):
    declarations = []
    try:
        set_files = sorted(aircraft_dir.glob("*-set.xml"))
    except OSError:
        set_files = []
    for set_file in set_files:
        root = _parse_xml(set_file)
        if root is None:
            continue
        for node in root.iter():
            if _tag(node) != "panel":
                continue
            path_value = _child_text(node, "path", "")
            if path_value:
                resolved = _resolve_reference(path_value, set_file.parent, aircraft_dir)
                if resolved:
                    declarations.append(resolved)
    return declarations


def _instrument_blocks(root):
    containers = [node for node in root.iter() if _tag(node) == "instruments"]
    blocks = []
    for container in containers:
        for child in list(container):
            child_tag = _tag(child)
            if child_tag == "instrument":
                blocks.append(child)
                continue
            # Legacy FlightGear syntax used a unique element name for each gauge.
            if (_child_text(child, "path") or child.attrib.get("include")) and (
                _child_text(child, "x") or _child_text(child, "y")
            ):
                blocks.append(child)
    return blocks


def _panel_parameter_values(root):
    """Read scalar panel <params> so instrument alias coordinates can resolve."""
    values = {}
    for node in root.iter():
        if _tag(node) != "params":
            continue
        for child in list(node):
            value = (child.text or "").strip()
            if value:
                try:
                    values[_tag(child)] = float(value)
                except (TypeError, ValueError):
                    continue
    return values


def _float_panel_value(element, name, params, default=None):
    """Read a numeric instrument field, including FlightGear params aliases."""
    child = next((node for node in list(element) if _tag(node) == name.lower()), None)
    if child is None:
        return default
    value = (child.text or "").strip()
    if value:
        try:
            return float(value)
        except (TypeError, ValueError):
            return default
    alias = child.attrib.get("alias", "").strip().replace("\\", "/")
    if alias:
        key = alias.rstrip("/").split("/")[-1].lower()
        return params.get(key, default)
    return default


def _panel_dimensions(root):
    panel_node = root
    for node in root.iter():
        if _tag(node) == "panel":
            panel_node = node
            break
    width = _float_text(panel_node, "w", DEFAULT_PANEL_WIDTH)
    height = _float_text(panel_node, "h", DEFAULT_PANEL_HEIGHT)
    return max(1.0, width), max(1.0, height)


def _candidate_info(path: Path, aircraft_dir: Path, declared_paths):
    root = _parse_xml(path)
    if root is None:
        return None
    blocks = _instrument_blocks(root)
    if not blocks:
        return None
    panel_width, panel_height = _panel_dimensions(root)
    panel_name = _child_text(root, "name", "") or path.stem
    try:
        relative = str(path.resolve().relative_to(aircraft_dir.resolve()))
    except (ValueError, OSError):
        relative = str(path)
    score = len(blocks) * 10
    if path.resolve() in declared_paths:
        score += 10000
    if "panel" in str(path).lower() or "panels" in str(path).lower():
        score += 100
    if path.name.lower() in {"panel.xml", "panel-main.xml", "panel-main-2d.xml"}:
        score += 50
    return {
        "path": str(path.resolve()),
        "relativePath": relative,
        "label": f"{panel_name}  ·  {len(blocks)} instruments  ·  {relative}",
        "name": panel_name,
        "count": len(blocks),
        "width": panel_width,
        "height": panel_height,
        "score": score,
    }


def discover_panels(aircraft_dir: str):
    aircraft = Path(aircraft_dir).expanduser().resolve()
    if not aircraft.is_dir():
        return []
    declared = _declared_panel_paths(aircraft)
    candidates = {}
    for path in declared:
        info = _candidate_info(path, aircraft, declared)
        if info:
            candidates[info["path"]] = info

    scanned = 0
    try:
        for current, dirs, names in os.walk(aircraft, followlinks=False):
            dirs[:] = sorted(
                [d for d in dirs if d not in {".git", "__pycache__", "Liveries"} and not d.startswith(".")],
                key=str.lower,
            )
            for name in sorted(names, key=str.lower):
                if not name.lower().endswith(".xml"):
                    continue
                scanned += 1
                if scanned > PANEL_SEARCH_LIMIT:
                    break
                path = Path(current) / name
                info = _candidate_info(path, aircraft, declared)
                if info:
                    candidates[info["path"]] = info
            if scanned > PANEL_SEARCH_LIMIT:
                break
    except (OSError, PermissionError):
        pass

    return sorted(
        candidates.values(),
        key=lambda item: (-item["score"], item["relativePath"].lower()),
    )


def _definition_metadata(reference, panel_path, aircraft_dir):
    result = {
        "definition_file": "",
        "definition_name": "",
        "base_width": None,
        "base_height": None,
        "property_paths": [],
        "definition_status": "unresolved",
    }
    resolved = _resolve_reference(reference, panel_path.parent, aircraft_dir) if reference else None
    if resolved is None:
        if reference:
            result["definition_status"] = "reference not found"
        else:
            result["definition_status"] = "no separate definition reference"
        return result

    result["definition_file"] = str(resolved)
    root = _parse_xml(resolved)
    if root is None:
        result["definition_status"] = "definition XML could not be parsed"
        return result

    result["definition_name"] = _child_text(root, "name", "")
    result["base_width"] = _float_text(root, "w-base", None)
    result["base_height"] = _float_text(root, "h-base", None)
    if result["base_width"] is None:
        result["base_width"] = _float_text(root, "w", None)
    if result["base_height"] is None:
        result["base_height"] = _float_text(root, "h", None)

    paths = []
    for node in root.iter():
        node_tag = _tag(node)
        if node_tag == "property":
            value = (node.text or "").strip()
            alias = node.attrib.get("alias", "").strip()
            value = value or alias
            if value.startswith("/"):
                paths.append(value)
        elif node_tag == "prop":
            alias = node.attrib.get("alias", "").strip()
            if alias.startswith("/"):
                paths.append(alias)
    result["property_paths"] = list(dict.fromkeys(paths))
    result["definition_status"] = "parsed"
    return result


def import_panel(panel_path: str, aircraft_dir: str):
    """Return (components, panel metadata, diagnostics)."""
    panel = Path(panel_path).expanduser().resolve()
    aircraft = Path(aircraft_dir).expanduser().resolve()
    try:
        panel.relative_to(aircraft)
    except ValueError:
        return [], {}, ["Panel path is outside the selected aircraft directory."]

    root = _parse_xml(panel)
    if root is None:
        return [], {}, ["Selected panel XML could not be parsed."]

    panel_width, panel_height = _panel_dimensions(root)
    panel_name = _child_text(root, "name", "") or panel.stem
    blocks = _instrument_blocks(root)
    panel_params = _panel_parameter_values(root)
    components = []
    diagnostics = []
    missing_position = 0
    unresolved = 0

    try:
        panel_relative = str(panel.relative_to(aircraft))
    except ValueError:
        panel_relative = str(panel)

    for index, block in enumerate(blocks):
        include = block.attrib.get("include", "").strip()
        path_ref = _child_text(block, "path", "").strip()
        definition_ref = include or path_ref
        definition = _definition_metadata(definition_ref, panel, aircraft)

        label = _child_text(block, "name", "") or definition["definition_name"]
        if not label:
            label = Path(definition_ref).stem if definition_ref else _tag(block).replace("-", " ").title()

        source_x = _float_panel_value(block, "x", panel_params, None)
        source_y = _float_panel_value(block, "y", panel_params, None)
        width = _float_panel_value(block, "w", panel_params, None) or definition["base_width"] or DEFAULT_INSTRUMENT_SIZE
        height = _float_panel_value(block, "h", panel_params, None) or definition["base_height"] or DEFAULT_INSTRUMENT_SIZE

        if source_x is None or source_y is None:
            missing_position += 1
            # Place unpositioned entries in a visible, non-overlapping fallback grid.
            col = index % 5
            row = index // 5
            canvas_x = 24 + col * (width + 18)
            canvas_y = 24 + row * (height + 18)
            position_status = "position missing in native panel; temporary grid position used"
        else:
            # FlightGear panel x/y are instrument centre coordinates, with a lower-left origin.
            canvas_x = max(0.0, source_x - width / 2.0)
            canvas_y = max(0.0, panel_height - source_y - height / 2.0)
            position_status = "native FlightGear centre coordinates converted to top-left canvas coordinates"

        if definition["definition_status"] in {"reference not found", "definition XML could not be parsed"}:
            unresolved += 1

        properties = {
            "unit": "",
            "property_path": definition["property_paths"][0] if definition["property_paths"] else "",
            "property_paths": definition["property_paths"],
            "description": f"Imported from FlightGear panel {panel_relative}",
            "imported": True,
            "definition_status": definition["definition_status"],
        }
        for child in list(block):
            tag = _tag(child)
            if tag == "params":
                # Preserve instrument parameter overrides without interpreting them.
                params = {}
                for param in list(child):
                    params[_tag(param)] = (param.text or "").strip()
                properties["parameters"] = params

        component = {
            "kind": "instrument",
            "family": "FlightGear XML instrument",
            "name": label,
            "x": float(canvas_x),
            "y": float(canvas_y),
            "width": float(width),
            "height": float(height),
            "properties": properties,
            "source": {
                "parser": "flightgear-panel-xml",
                "panel_file": panel_relative,
                "definition_reference": definition_ref,
                "definition_file": definition["definition_file"],
                "source_x": source_x,
                "source_y": source_y,
                "coordinate_system": "flightgear-centre-lower-left",
                "position_status": position_status,
                "opaque_native_element": ET.tostring(block, encoding="unicode"),
                "definition_status": definition["definition_status"],
            },
        }
        components.append(component)

    metadata = {
        "panel_name": panel_name,
        "panel_file": panel_relative,
        "panel_width": panel_width,
        "panel_height": panel_height,
        "coordinate_system": "flightgear-centre-lower-left",
        "importer": "flightgear-panel-xml",
        "imported_instruments": len(components),
        "unresolved_definitions": unresolved,
        "missing_positions": missing_position,
    }
    if unresolved:
        diagnostics.append(f"{unresolved} instrument definition reference(s) could not be resolved; native XML is retained.")
    if missing_position:
        diagnostics.append(f"{missing_position} instrument(s) had no x/y placement; temporary canvas positions were assigned.")
    return components, metadata, diagnostics


def find_3d_cockpit_sources(aircraft_dir: str):
    aircraft = Path(aircraft_dir).expanduser().resolve()
    matches = []
    try:
        for current, dirs, names in os.walk(aircraft, followlinks=False):
            dirs[:] = [d for d in dirs if d not in {".git", "__pycache__", "Liveries"} and not d.startswith(".")]
            for name in names:
                low = name.lower()
                suffix = Path(name).suffix.lower()
                if suffix not in {".xml", ".ac", ".obj"}:
                    continue
                if "cockpit" in low or "interior" in low:
                    full = Path(current) / name
                    try:
                        rel = str(full.relative_to(aircraft))
                    except ValueError:
                        rel = str(full)
                    matches.append(rel)
    except (OSError, PermissionError):
        pass
    return sorted(set(matches), key=str.lower)
