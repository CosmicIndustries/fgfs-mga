"""FlightGear 3D model graph importer and Qt Quick 3D scene builder.

Reads FlightGear model XML and AC3D geometry without changing source aircraft
files. Static geometry and materials are converted into a GPU-rendered Quick 3D
scene; FlightGear runtime animations and property states are not fabricated.
"""
from __future__ import annotations

import copy
import hashlib
import json
import math
import os
import re
import subprocess
import shutil
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

from .ac3d import export_obj


def _tag(node):
    return node.tag.rsplit("}", 1)[-1].lower()


def _child(node, tag):
    return next((n for n in list(node) if _tag(n) == tag), None)


def _text(node, tag, default=""):
    child = _child(node, tag)
    return (child.text or "").strip() if child is not None else default


def _num(node, tag, default=0.0):
    try:
        return float(_text(node, tag, str(default)))
    except (TypeError, ValueError):
        return default


def resolve_fg_path(reference: str, source_file: str | Path, aircraft_dir: str | Path,
                    fg_root: str | Path | None = None) -> Path | None:
    if not reference:
        return None
    source = Path(source_file).expanduser().resolve()
    aircraft = Path(aircraft_dir).expanduser().resolve()
    fg = Path(fg_root or os.environ.get("FG_ROOT", "")).expanduser() if (fg_root or os.environ.get("FG_ROOT")) else None
    ref = Path(reference.strip().replace("\\", "/")).expanduser()
    probes = []
    if ref.is_absolute():
        probes.append(ref)
    else:
        probes.append(source.parent / ref)
        probes.append(aircraft / ref)
        probes.append(aircraft.parent / ref)
        probes.append(aircraft.parent.parent / ref)
        # FlightGear maps "Aircraft/<folder>/..." onto every --fg-aircraft directory, whatever that directory
        # is called; the aircraft's own parent is one of them, so try it there too.
        if len(ref.parts) > 2 and ref.parts[0] == "Aircraft":
            probes.append(aircraft.parent / Path(*ref.parts[1:]))
        if fg:
            probes.append(fg / ref)
            probes.append(fg / "Aircraft" / ref)
    seen = set()
    for probe in probes:
        try:
            resolved = probe.resolve()
            if resolved in seen:
                continue
            seen.add(resolved)
            if resolved.is_file():
                return resolved
        except (OSError, RuntimeError):
            continue
    return None


def discover_model_profiles(aircraft_dir: str, fg_root: str | None = None):
    aircraft = Path(aircraft_dir).expanduser().resolve()
    profiles = []
    for set_file in sorted(aircraft.glob("*-set.xml"), key=lambda p: p.name.lower()):
        chain = _set_file_chain(set_file)
        if not chain:
            continue
        # A variant -set.xml often names only what differs and inherits <sim><model><path> (and even its
        # description) from the file it includes; take each from the nearest file in the include chain.
        model_ref, model_source, description = "", set_file, ""
        for chain_file, chain_root in chain:
            sim_node = _child(chain_root, "sim")
            sim_node = sim_node if sim_node is not None else chain_root
            model = _child(sim_node, "model")
            if not model_ref and model is not None and _text(model, "path"):
                model_ref, model_source = _text(model, "path"), chain_file
            if not description:
                description = _text(sim_node, "description", "")
        root = chain[0][1]
        sim = _child(root, "sim")
        sim = sim if sim is not None else root
        model_path = resolve_fg_path(model_ref, model_source, aircraft, fg_root)
        # This graph builder consumes FlightGear model XML. Direct AC3D paths
        # (including placeholder "nothing.ac" profiles) are not XML profiles.
        if not model_path or Path(model_path).suffix.lower() != ".xml" or not Path(model_path).is_file():
            continue
        # Some multiplayer/remote-seat variants intentionally point to a null
        # AC3D placeholder. They are valid FlightGear variants, but not cockpit
        # geometry profiles and must not be offered in the 3D editor.
        try:
            model_root = ET.parse(model_path).getroot()
        except (OSError, ET.ParseError):
            continue
        geometry_ref = _text(model_root, "path", "").strip()
        if Path(geometry_ref).name.lower() in {"null.ac", "nothing.ac"}:
            continue
        description = description or set_file.stem
        profiles.append({
            "id": str(set_file.resolve()),
            "name": description,
            "setFile": str(set_file.resolve()),
            "modelFile": str(model_path),
            "modelReference": model_ref,
            "primary": _text(sim, "primary-set", "false").lower() in {"true", "1", "yes"},
        })
    return profiles


def _set_file_chain(set_file: Path, limit: int = 8):
    """[(path, root)] for a -set.xml and the files it includes, nearest first. FlightGear looks an include up
    beside the including file, then in the aircraft folder's parent (for "../Other/x-set.xml" style paths)."""
    chain = []
    current = Path(set_file)
    seen = set()
    while current.is_file() and current.resolve() not in seen and len(chain) < limit:
        seen.add(current.resolve())
        try:
            root = ET.parse(current).getroot()
        except (OSError, ET.ParseError):
            break
        chain.append((current, root))
        include = root.attrib.get("include", "").strip()
        if not include:
            break
        candidate = (current.parent / include).resolve()
        if not candidate.is_file():
            candidate = (current.parent.parent / include).resolve()
        current = candidate
    return chain


def _profile_options(set_file: Path):
    """Merge aircraft defaults with the user's saved FlightGear aircraft options."""
    options = {}
    current = set_file
    seen = set()
    while current.is_file() and current not in seen:
        seen.add(current)
        try:
            root = ET.parse(current).getroot()
        except (OSError, ET.ParseError):
            break
        option_nodes = [n for n in root.iter() if _tag(n) == "options"]
        for option_node in option_nodes:
            for node in option_node.iter():
                if node is option_node or list(node):
                    continue
                key = node.tag.rsplit("}", 1)[-1]
                value = (node.text or "").strip()
                if key and value:
                    options[f"options/{key}"] = value
        include = root.attrib.get("include", "").strip()
        if not include:
            break
        candidate = (current.parent / include).resolve()
        if not candidate.is_file():
            candidate = (current.parent.parent / include).resolve()
        current = candidate

    # The PA28 aircraft stores the active AircraftConfig Center choices in
    # FG_HOME/Export/PA28-config.xml. Those must override the PropertyList
    # defaults, or mutually-exclusive 3D instrument variants all get imported.
    fg_home = Path(os.environ.get("FG_HOME") or (Path.home() / ".fgfs")).expanduser()
    config_file = fg_home / "Export" / f"{set_file.parent.name}-config.xml"
    if config_file.is_file():
        try:
            saved = ET.parse(config_file).getroot()
            for node in list(saved):
                if list(node):
                    continue
                key = node.tag.rsplit("}", 1)[-1]
                value = (node.text or "").strip()
                if key and value:
                    options[f"options/{key}"] = value
        except (OSError, ET.ParseError):
            pass
    # AircraftConfig Center derives the texture path from the saved finish choice.
    # Recreate that deterministic mapping so the offline scene matches the aircraft.
    panel_texture = options.get("options/panel-texture", "").strip()
    if panel_texture:
        options["options/panel-texture-path"] = f"panel-{panel_texture}.png"
    return options


def _condition_truth(value):
    if value is None:
        return None
    raw = str(value).strip().lower()
    if raw in {"", "0", "0.0", "false", "off", "no", "none"}:
        return False
    if raw in {"1", "1.0", "true", "on", "yes"}:
        return True
    try:
        return float(raw) != 0.0
    except ValueError:
        return True


def _condition_values_equal(left, right):
    a, b = str(left).strip(), str(right).strip()
    try:
        return float(a) == float(b)
    except (TypeError, ValueError):
        return a.casefold() == b.casefold()


def _evaluate_condition_node(node, options):
    """Tri-state FlightGear condition evaluator: True / False / None (unknown)."""
    tag = _tag(node)
    if tag == "condition":
        values = [_evaluate_condition_node(child, options) for child in list(node)]
        if not values:
            return True
        if False in values:
            return False
        return None if None in values else True
    if tag in {"true", "always"}:
        return True
    if tag in {"false", "never"}:
        return False
    if tag == "property":
        key = (node.text or "").strip().lstrip("/")
        return _condition_truth(options.get(key))
    if tag in {"equals", "not-equals", "less-than", "greater-than", "less-than-equals", "greater-than-equals"}:
        property_node = _child(node, "property")
        value_node = _child(node, "value")
        if property_node is None or value_node is None:
            return None
        key = (property_node.text or "").strip().lstrip("/")
        actual = options.get(key)
        expected = (value_node.text or "").strip()
        if actual is None:
            return None
        if tag == "equals":
            return _condition_values_equal(actual, expected)
        if tag == "not-equals":
            return not _condition_values_equal(actual, expected)
        try:
            a, b = float(actual), float(expected)
        except (TypeError, ValueError):
            return None
        return {
            "less-than": a < b,
            "greater-than": a > b,
            "less-than-equals": a <= b,
            "greater-than-equals": a >= b,
        }[tag]
    if tag == "not":
        values = [_evaluate_condition_node(child, options) for child in list(node)]
        if not values:
            return None
        result = values[0] if len(values) == 1 else (
            False if False in values else None if None in values else True
        )
        return None if result is None else not result
    if tag == "and":
        values = [_evaluate_condition_node(child, options) for child in list(node)]
        if False in values:
            return False
        return None if None in values else True
    if tag == "or":
        values = [_evaluate_condition_node(child, options) for child in list(node)]
        if True in values:
            return True
        return None if None in values else False
    return None


def _model_condition_state(model_node, options):
    condition = _child(model_node, "condition")
    return True if condition is None else _evaluate_condition_node(condition, options)


def _merge_element_override(base: ET.Element, override: ET.Element) -> ET.Element:
    """Merge a sparse FlightGear XML override without discarding inherited fields."""
    result = copy.deepcopy(base)
    result.attrib.update(override.attrib)
    if override.text is not None:
        result.text = override.text
    for child in list(override):
        tag = _tag(child)
        existing = next((item for item in list(result) if _tag(item) == tag), None)
        if tag == "condition":
            # A child model's condition replaces the inherited condition.
            for item in list(result):
                if _tag(item) == "condition":
                    result.remove(item)
            result.append(copy.deepcopy(child))
        elif existing is None:
            result.append(copy.deepcopy(child))
        elif list(child):
            merged = _merge_element_override(existing, child)
            index = list(result).index(existing)
            result.remove(existing)
            result.insert(index, merged)
        else:
            existing.text = child.text
            existing.attrib.update(child.attrib)
    return result


def _merge_model_tree(path: Path, seen=None):
    seen = seen or set()
    path = path.resolve()
    if path in seen:
        raise ValueError(f"Cyclic PropertyList include: {path}")
    seen.add(path)
    try:
        root = ET.parse(path).getroot()
    except (OSError, ET.ParseError) as exc:
        raise ValueError(f"Cannot parse model XML {path}: {exc}") from exc

    include = root.attrib.get("include", "").strip()
    merged = ET.Element("PropertyList")
    if include:
        base_path = (path.parent / include).resolve()
        if not base_path.is_file():
            raise FileNotFoundError(f"Model XML include not found: {include} from {path}")
        merged = _merge_model_tree(base_path, seen)

    models = [copy.deepcopy(n) for n in list(merged) if _tag(n) == "model"]
    others = [copy.deepcopy(n) for n in list(merged) if _tag(n) != "model"]
    for child in list(root):
        if _tag(child) == "model":
            indexed = child.attrib.get("n")
            if indexed is not None:
                try:
                    index = int(indexed)
                except ValueError:
                    models.append(copy.deepcopy(child))
                    continue
                while len(models) <= index:
                    models.append(ET.Element("model"))
                if list(models[index]) or models[index].attrib:
                    models[index] = _merge_element_override(models[index], child)
                else:
                    models[index] = copy.deepcopy(child)
                models[index].attrib.pop("n", None)
            else:
                models.append(copy.deepcopy(child))
        elif _tag(child) == "path":
            # The base AC mesh is inherited unless this profile declares another.
            existing_path = next((i for i, n in enumerate(others) if _tag(n) == "path"), None)
            if existing_path is None:
                others.insert(0, copy.deepcopy(child))
            else:
                others[existing_path] = copy.deepcopy(child)
        elif _tag(child) not in {"fileheader"}:
            others.append(copy.deepcopy(child))
    result = ET.Element("PropertyList")
    for child in others:
        result.append(child)
    for model in models:
        result.append(model)
    seen.remove(path)
    return result


def _false_condition(model):
    condition = _child(model, "condition")
    if condition is None:
        return False
    return any(_tag(node) == "false" for node in condition.iter())


def _condition_summary(model):
    condition = _child(model, "condition")
    if condition is None:
        return ""
    props = []
    for node in condition.iter():
        if _tag(node) == "property" and (node.text or "").strip():
            props.append((node.text or "").strip())
    return "Conditional: " + ", ".join(dict.fromkeys(props)) if props else "Conditional model"


def _euler_matrix(roll, pitch, heading):
    rx, ry, rz = map(math.radians, (roll, pitch, heading))
    cx, sx = math.cos(rx), math.sin(rx)
    cy, sy = math.cos(ry), math.sin(ry)
    cz, sz = math.cos(rz), math.sin(rz)
    return (
        (cz*cy, cz*sy*sx - sz*cx, cz*sy*cx + sz*sx),
        (sz*cy, sz*sy*sx + cz*cx, sz*sy*cx - cz*sx),
        (-sy, cy*sx, cy*cx),
    )


def _matrix_mul(a, b):
    return tuple(tuple(sum(a[r][k]*b[k][c] for k in range(3)) for c in range(3)) for r in range(3))


def _matrix_vec(a, v):
    return tuple(sum(a[r][k]*v[k] for k in range(3)) for r in range(3))


# FlightGear model XML offsets use X-forward / Y-right / Z-up.
# FlightGear's AC3D cockpit meshes use X-forward / Y-up / Z-left.
# Convert the accumulated XML transform into the AC3D mesh frame before
# attaching a child AC file. This is a proper +90/-90 degree basis rotation,
# not a reflection: (x, y, z)_FG -> (x, z, -y)_AC3D.
_FG_TO_AC3D = (
    (1.0, 0.0, 0.0),
    (0.0, 0.0, 1.0),
    (0.0, -1.0, 0.0),
)
_AC3D_TO_FG = tuple(tuple(_FG_TO_AC3D[c][r] for c in range(3)) for r in range(3))


def _fg_to_ac3d_position(position):
    return _matrix_vec(_FG_TO_AC3D, position)


def _fg_to_ac3d_rotation(rotation):
    return _matrix_mul(_matrix_mul(_FG_TO_AC3D, rotation), _AC3D_TO_FG)


def _transform_child(parent_rot, parent_pos, model_node, scale=(1.0, 1.0, 1.0)):
    offsets = _child(model_node, "offsets")
    if offsets is None:
        offsets = ET.Element("offsets")
    local_pos = (_num(offsets, "x-m"), _num(offsets, "y-m"), _num(offsets, "z-m"))
    local_rot = _euler_matrix(
        _num(offsets, "roll-deg"),
        _num(offsets, "pitch-deg"),
        _num(offsets, "heading-deg"),
    )
    local_pos = tuple(local_pos[i] * scale[i] for i in range(3))
    combined_rot = _matrix_mul(parent_rot, local_rot)
    shifted = _matrix_vec(parent_rot, local_pos)
    combined_pos = tuple(parent_pos[i] + shifted[i] for i in range(3))
    return combined_rot, combined_pos


_EXTERIOR_MODEL_TOKENS = (
    "redlight", "greenlight", "rednav", "greennav", "navlight",
    "tailnav", "beacon", "strobe", "landinglight", "landing-light",
    "tyre-smoke", "tyresmoke", "wheel-smoke",
)


def _cockpit_mesh_exclusion(name: str, reference: str, position):
    """Exclude only semantically identifiable exterior fixtures, not by global coordinates."""
    identity = (str(name) + " " + Path(str(reference)).stem).lower().replace("_", "-")
    compact = identity.replace("-", "").replace(" ", "")
    if any(token.replace("-", "") in compact for token in _EXTERIOR_MODEL_TOKENS):
        return "external light/airframe fixture"
    # Do not apply a fixed world-coordinate envelope here. Aircraft model XML
    # offsets are relative to each aircraft's own model origin; a PA-28-sized
    # box silently discards valid cockpit controls in larger aircraft (e.g.
    # the AN-2). Keep only semantic exclusions that are unambiguously external.
    return ""


def _model_scales(root):
    scales = {}
    for animation in root.iter():
        if _tag(animation) != "animation" or _text(animation, "type").lower() != "scale":
            continue
        names = [_text(animation, "object-name")]
        names = [n for n in names if n]
        xyz = (
            _num(animation, "x-offset", 1.0),
            _num(animation, "y-offset", 1.0),
            _num(animation, "z-offset", 1.0),
        )
        for name in names:
            scales[name] = xyz
    return scales


def _model_geometry_pivots(parts):
    """Return geometry-centre pivots in FlightGear metres, grouped by model ID.

    Each AC3D part is bounded in its own FlightGear model-origin frame by the
    existing OBJ exporter. Its accumulated scene offset is then applied before
    combining bounds, so nested XML model references share a true world pivot.
    """
    grouped = {}
    for part in parts:
        grouped.setdefault(part.get("model_id", "root-shell"), []).append(part)
    pivots = {}
    with tempfile.TemporaryDirectory(prefix="panel-studio-pivots-") as temp:
        root = Path(temp)
        for model_id, model_parts in grouped.items():
            lo = [float("inf")] * 3
            hi = [float("-inf")] * 3
            for index, part in enumerate(model_parts):
                try:
                    stats = export_obj([part], root / f"{index:04d}.obj", cockpit_only_root=False)
                    local_min = stats["bounds_min"]
                    local_max = stats["bounds_max"]
                    offset = part.get("offset", (0.0, 0.0, 0.0))
                    for axis in range(3):
                        lo[axis] = min(lo[axis], float(local_min[axis]) + float(offset[axis]))
                        hi[axis] = max(hi[axis], float(local_max[axis]) + float(offset[axis]))
                except (OSError, ValueError, KeyError, TypeError):
                    continue
            if all(math.isfinite(value) for value in lo + hi):
                centre_ac = tuple((lo[i] + hi[i]) * 0.5 for i in range(3))
                centre_fg = _matrix_vec(_AC3D_TO_FG, centre_ac)
                pivots[model_id] = [float(value) for value in centre_fg]
    return pivots


def build_cockpit_model_graph(
    profile: dict,
    aircraft_dir: str,
    fg_root: str | None = None,
):
    aircraft = Path(aircraft_dir).expanduser().resolve()
    set_file = Path(profile["setFile"]).resolve()
    model_root = Path(profile["modelFile"]).resolve()
    options = _profile_options(set_file)
    parts = []
    inventory = []
    warnings = []
    visited = set()
    model_xml_files = set()
    texture_overrides = {}
    profile_root = _merge_model_tree(model_root)
    model_count = 0

    def add_ac(path: Path, rot, pos, label, root_filter=False, model_id="root-shell"):
        if not path.is_file():
            warnings.append(f"Missing AC3D geometry: {path}")
            return
        part_id = f"part-{len(parts) + 1:03d}"
        # Model XML placement is expressed in FlightGear axes; the AC3D
        # vertices and their local object transforms are already Y-up.
        ac3d_rot = _fg_to_ac3d_rotation(rot)
        ac3d_pos = _fg_to_ac3d_position(pos)
        parts.append({
            "path": str(path),
            "id": part_id,
            "model_id": model_id,
            "rotation": [0.0, 0.0, 0.0],
            "rotation_matrix": [list(row) for row in ac3d_rot],
            "offset": list(ac3d_pos),
            "root_filter": bool(root_filter),
            "label": label,
            "source_offset_fg": list(pos),
        })

    def walk_xml(xml_path: Path, parent_rot, parent_pos, depth=0, root_model=False, owner_model_id="root-shell"):
        nonlocal model_count
        if depth > 18:
            warnings.append(f"Model include depth exceeded at {xml_path}")
            return
        key = (str(xml_path.resolve()), tuple(round(v, 5) for v in parent_pos))
        if key in visited:
            return
        visited.add(key)
        root = _merge_model_tree(xml_path)
        model_xml_files.add(xml_path.resolve())
        model_scale = _model_scales(root)
        # Static fallback textures from FlightGear material animations are
        # authoritative over the raw AC3D texture field for that object.
        for animation in root.iter():
            if _tag(animation) != "animation" or _text(animation, "type").lower() != "material":
                continue
            texture_property = _text(animation, "texture-prop").strip().lstrip("/")
            texture_ref = options.get(texture_property, "") if texture_property else ""
            if not texture_ref:
                texture_ref = _text(animation, "texture")
            if not texture_ref:
                continue
            texture_path = resolve_fg_path(texture_ref, xml_path, aircraft, fg_root)
            if not texture_path:
                continue
            for child in animation.iter():
                if _tag(child) == "object-name" and (child.text or "").strip():
                    texture_overrides[(child.text or "").strip()] = str(texture_path)
        base_path = _text(root, "path")
        if base_path:
            resolved = resolve_fg_path(base_path, xml_path, aircraft, fg_root)
            if resolved and resolved.suffix.lower() == ".ac":
                add_ac(resolved, parent_rot, parent_pos, xml_path.stem, root_filter=root_model, model_id=owner_model_id)
            elif resolved and resolved.suffix.lower() == ".xml":
                walk_xml(resolved, parent_rot, parent_pos, depth + 1, root_model=False, owner_model_id=owner_model_id)
            elif resolved:
                warnings.append(f"Unsupported model geometry type: {resolved.suffix} ({resolved})")
            else:
                warnings.append(f"Model path not found: {base_path} in {xml_path}")

        for model_node in [n for n in list(root) if _tag(n) == "model"]:
            name = _text(model_node, "name", "unnamed model")
            reference = _text(model_node, "path")
            if not reference:
                continue
            scale = model_scale.get(name, (1.0, 1.0, 1.0))
            child_rot, child_pos = _transform_child(parent_rot, parent_pos, model_node, scale)
            resolved = resolve_fg_path(reference, xml_path, aircraft, fg_root)
            model_count += 1
            condition = _condition_summary(model_node)
            condition_state = _model_condition_state(model_node, options)
            record = {
                "id": f"model-{model_count}",
                "name": name,
                "reference": reference,
                "resolvedPath": str(resolved) if resolved else "",
                "format": resolved.suffix.lower() if resolved else "missing",
                "position": {"x": child_pos[0], "y": child_pos[1], "z": child_pos[2]},
                "rotation": {
                    "roll": _num(_child(model_node, "offsets"), "roll-deg"),
                    "pitch": _num(_child(model_node, "offsets"), "pitch-deg"),
                    "heading": _num(_child(model_node, "offsets"), "heading-deg"),
                },
                "scale": list(scale),
                "condition": condition,
                "conditionActive": condition_state,
                "conditionStatus": "active" if condition_state is True else "inactive" if condition_state is False else "unresolved",
                "meshIncluded": condition_state is not False,
                "meshExclusionReason": "" if condition_state is not False else "inactive FlightGear condition",
            }
            inventory.append(record)
            if condition_state is False:
                continue
            if condition_state is None and condition:
                warnings.append(f"Unresolved model condition · {name}: {condition}")
            if not resolved:
                record["meshIncluded"] = False
                record["meshExclusionReason"] = "model reference not found"
                warnings.append(f"Model reference not found: {reference} in {xml_path}")
                continue
            exclusion = _cockpit_mesh_exclusion(name, reference, child_pos)
            if exclusion:
                record["meshIncluded"] = False
                record["meshExclusionReason"] = exclusion
                warnings.append(f"Excluded from cockpit mesh · {name} ({exclusion})")
                continue
            if resolved.suffix.lower() == ".ac":
                add_ac(resolved, child_rot, child_pos, name, root_filter=False, model_id=record["id"])
            elif resolved.suffix.lower() == ".xml":
                walk_xml(resolved, child_rot, child_pos, depth + 1, root_model=False, owner_model_id=record["id"])

    identity = ((1,0,0),(0,1,0),(0,0,1))
    walk_xml(model_root, identity, (0.0, 0.0, 0.0), 0, root_model=True)
    geometry_pivots = _model_geometry_pivots(parts)
    for record in inventory:
        pivot = geometry_pivots.get(record["id"])
        if pivot is not None:
            record["pivotPositionFg"] = pivot

    mesh_owner_ids = {part.get("model_id") for part in parts}
    for record in inventory:
        if record.get("meshIncluded") and record.get("id") not in mesh_owner_ids:
            record["meshIncluded"] = False
            record["meshExclusionReason"] = "logical model wrapper · child model references own the geometry"
    fingerprint_files = {set_file, model_root}
    fingerprint_files.update(model_xml_files)
    fingerprint_files.update(Path(value) for value in texture_overrides.values())
    fingerprint_files.update(Path(p["path"]) for p in parts)
    fingerprint = hashlib.sha256()
    fingerprint.update(json.dumps(options, sort_keys=True).encode("utf-8"))
    for path in sorted(fingerprint_files, key=str):
        try:
            stat = path.stat()
            fingerprint.update(f"{path}:{stat.st_mtime_ns}:{stat.st_size}".encode())
        except OSError:
            pass
    return {
        "profile": profile,
        "options": options,
        "parts": parts,
        "inventory": inventory,
        "texture_overrides": texture_overrides,
        "warnings": list(dict.fromkeys(warnings)),
        "model_count": len(inventory),
        "mesh_part_count": len(parts),
        "signature": fingerprint.hexdigest(),
    }



def _qml_matching_brace(source: str, open_index: int) -> int:
    depth = 0
    quote = ""
    escaped = False
    line_comment = False
    block_comment = False
    i = open_index
    while i < len(source):
        c = source[i]
        nxt = source[i + 1] if i + 1 < len(source) else ""
        if line_comment:
            if c == "\n":
                line_comment = False
        elif block_comment:
            if c == "*" and nxt == "/":
                block_comment = False
                i += 1
        elif quote:
            if escaped:
                escaped = False
            elif c == "\\":
                escaped = True
            elif c == quote:
                quote = ""
        elif c in {"\"", "'"}:
            quote = c
        elif c == "/" and nxt == "/":
            line_comment = True
            i += 1
        elif c == "/" and nxt == "*":
            block_comment = True
            i += 1
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return i
        i += 1
    raise ValueError("Unbalanced QML braces in generated cockpit scene")


def _wrap_editable_cockpit_parts(scene_file: Path, graph: dict):
    """Group Balsam Models into editable per-FlightGear-reference Nodes."""
    source = scene_file.read_text(encoding="utf-8")
    root_marker = "    id: node\n"
    if root_marker in source:
        source = source.replace(root_marker, root_marker + "    property var transformOverrides: ({})\n", 1)
    else:
        root_match = re.search(r"(^Node\s*\{)", source, re.MULTILINE)
        if not root_match:
            raise RuntimeError("Balsam scene root node was not found for transform binding")
        source = source[:root_match.end()] + "\n    id: node\n    property var transformOverrides: ({})" + source[root_match.end():]
    marker = source.find("// Nodes:")
    container_start = source.find("Node {", marker)
    if marker < 0 or container_start < 0:
        raise RuntimeError("Generated Quick 3D scene node container not found")
    container_open = source.find("{", container_start)
    container_end = _qml_matching_brace(source, container_open)
    container = source[container_start:container_end + 1]
    base_index = container_open - container_start

    parts = {item["id"]: item for item in graph.get("parts", [])}
    model_pivots = {item["id"]: item.get("pivotPositionFg") for item in graph.get("inventory", [])}
    models_by_part = {}
    spans = []
    i = base_index + 1
    depth = 1
    while i < len(container) - 1:
        if depth == 1 and container.startswith("Model", i):
            brace = i + 5
            while brace < len(container) and container[brace].isspace():
                brace += 1
            if brace < len(container) and container[brace] == "{":
                end = _qml_matching_brace(container, brace)
                block = container[i:end + 1]
                # Qt Quick 3D Models are not guaranteed to participate in
                # View3D.pick() unless pickable is explicitly enabled.
                block = re.sub(
                    r'(objectName:\s*"PS_(?:model-\d+|root-shell)_(?:part-\d+)__[^"]+")',
                    r'\1\n            pickable: true',
                    block,
                    count=1,
                )
                match = re.search(
                    r'objectName:\s*"PS_(root-shell|model-\d+)_(part-\d+)__[^"]+"',
                    block,
                )
                if not match:
                    raise RuntimeError("Generated mesh node has no editable source-model identity")
                model_token, part_token = match.groups()
                model_id = model_token
                part_id = part_token
                if part_id not in parts:
                    raise RuntimeError(f"Generated mesh refers to unknown part ID {part_id}")
                models_by_part.setdefault(part_id, []).append(block)
                spans.append((i, end + 1))
                i = end + 1
                continue
        c = container[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
        i += 1

    if not spans:
        raise RuntimeError("No individually addressable cockpit Model objects found in Balsam output")

    wrappers = []
    for part_id, blocks in models_by_part.items():
        part = parts[part_id]
        model_id = part.get("model_id", "root-shell")
        x, y, z = (float(v) for v in part.get("offset", (0, 0, 0)))
        pivot_fg = model_pivots.get(model_id)
        if pivot_fg and len(pivot_fg) == 3:
            # AC3D geometry and part offsets are already in the Y-up
            # Quick 3D basis. Convert the FlightGear pivot once into that
            # basis, then localize it against this part's AC3D-space offset.
            px = float(pivot_fg[0]) - x
            py = float(pivot_fg[2]) - y
            pz = -float(pivot_fg[1]) - z
        else:
            px, py, pz = (0.0, 0.0, 0.0)
        safe = part_id.replace("-", "_")
        models_source = "\n".join("            " + block.replace("\n", "\n            ") for block in blocks)
        wrappers.append(
            f"""        Node {{
            id: editable_{safe}
            objectName: "{part_id}"
            property string sourceModelId: "{model_id}"
            property real baseX: {x:.9f}
            property real baseY: {y:.9f}
            property real baseZ: {z:.9f}
            pivot: Qt.vector3d({px:.9f}, {py:.9f}, {pz:.9f})
            position: {{
                var override = node.transformOverrides[sourceModelId]
                var delta = override && override.translationFg ? override.translationFg : [0, 0, 0]
                return Qt.vector3d(baseX + Number(delta[0]), baseY + Number(delta[2]), baseZ - Number(delta[1]))
            }}
            eulerRotation: {{
                var override = node.transformOverrides[sourceModelId]
                var r = override && override.rotationSceneDeg ? override.rotationSceneDeg : [0, 0, 0]
                return Qt.vector3d(Number(r[0]), Number(r[1]), Number(r[2]))
            }}
            scale: {{
                var override = node.transformOverrides[sourceModelId]
                var s = override && override.scaleScene ? override.scaleScene : [1, 1, 1]
                return Qt.vector3d(Number(s[0]), Number(s[1]), Number(s[2]))
            }}
            {models_source}
        }}"""
        )

    first, last = spans[0][0], spans[-1][1]
    wrapped = container[:first] + "\n" + "\n".join(wrappers) + "\n" + container[last:]
    scene_file.write_text(source[:container_start] + wrapped + source[container_end + 1:], encoding="utf-8")
    return {"editablePartCount": len(models_by_part), "modelNodeCount": len(spans)}


def _cockpit_camera_frame(obj_path: Path, graph: dict):
    """Derive a safe pilot-side camera frame from exported cockpit geometry."""
    groups = {}
    group = "(none)"
    part_offsets = {
        part.get("model_id", "root-shell"): tuple(float(v) for v in part.get("offset", (0, 0, 0)))
        for part in graph.get("parts", [])
    }
    for line in obj_path.open("r", encoding="utf-8", errors="replace"):
        if line.startswith("g "):
            group = line[2:].strip().lower()
            groups.setdefault(group, [])
            continue
        if not line.startswith("v "):
            continue
        try:
            point = [float(value) for value in line.split()[1:4]]
        except (TypeError, ValueError):
            continue
        if len(point) == 3:
            groups.setdefault(group, []).append(point)

    minimum = [float("inf")] * 3
    maximum = [float("-inf")] * 3
    vertices = 0
    # The root AC file is commonly the complete exterior aircraft model, not
    # the pilot's cockpit envelope. When separately referenced cockpit models
    # exist, keep the root shell visible in the scene but do not let its wings,
    # tail, or fuselage dictate the pilot-camera framing.
    has_cockpit_submodels = any(
        re.match(r"^ps_model-\d+_", name) and len(points) >= 3
        for name, points in groups.items()
    )
    for name, points in groups.items():
        # Unnamed OBJ vertices are converter leftovers (not addressable
        # cockpit model parts); omit them from pilot camera framing.
        if name == "(none)":
            continue
        # The exporter includes zero-area axis/arrow helpers. Some are nested
        # under model-specific names (e.g. yoke axis), so identify them by
        # their two-vertex line geometry rather than relying only on labels.
        if any(name.endswith("__" + axis) for axis in ("x", "y", "z", "arrow")):
            continue
        if len(points) < 3:
            continue
        model_match = re.match(r"^ps_(root-shell|model-\d+)_", name)
        model_id = model_match.group(1) if model_match else "root-shell"
        if has_cockpit_submodels and model_id == "root-shell":
            continue
        offset = part_offsets.get(model_id, (0.0, 0.0, 0.0))
        for point in points:
            # Exported OBJ vertices and FlightGear model offsets have both
            # already been transformed into AC3D's Y-up basis, which is also
            # Qt Quick 3D's scene basis. Do not rotate this geometry again.
            scene_point = tuple(point[axis] + offset[axis] for axis in range(3))
            vertices += 1
            for axis in range(3):
                minimum[axis] = min(minimum[axis], scene_point[axis])
                maximum[axis] = max(maximum[axis], scene_point[axis])
    if not vertices:
        return {"position": [-2.8, 0.8, 0.0], "target": [-0.7, 0.1, 0.0], "fieldOfView": 65}
    center = [(minimum[i] + maximum[i]) * 0.5 for i in range(3)]
    x_span = maximum[0] - minimum[0]
    # This is a pilot-eye view, not an exterior framing shot. Keep the camera
    # close to the cockpit envelope; using the full aircraft's X extent put
    # the eye outside the fuselage on long aircraft.
    distance = max(0.65, min(1.5, x_span * 0.22))
    eye_height = max(0.25, min(0.7, (maximum[1] - minimum[1]) * 0.45))
    return {
        "position": [round(center[0] - distance, 5), round(center[1] + eye_height, 5), round(center[2], 5)],
        "target": [round(center[0], 5), round(center[1], 5), round(center[2], 5)],
        "fieldOfView": 65,
        "boundsMin": [round(value, 5) for value in minimum],
        "boundsMax": [round(value, 5) for value in maximum],
        "vertexCount": vertices,
    }


def render_cockpit_preview(graph: dict, output_root: str | None = None):
    """Build a cached Qt Quick 3D scene; the display is rendered by the GPU in-app."""
    import PySide6

    root = Path(output_root).expanduser().resolve() if output_root else (
        Path.home() / ".cache" / "panel-studio" / "cockpit3d"
    )
    converter_version = "qtquick3d-balsam-r24-cockpit-envelope-camera"
    cache_signature = hashlib.sha256(
        f"{graph['signature']}:{converter_version}".encode()
    ).hexdigest()
    cache = root / cache_signature[:20]
    cache.mkdir(parents=True, exist_ok=True)
    scene_file = cache / "Cockpit.qml"
    manifest = cache / "cockpit-manifest.json"

    if scene_file.is_file() and manifest.is_file():
        try:
            saved = json.loads(manifest.read_text(encoding="utf-8"))
            if (saved.get("signature") == graph["signature"]
                    and saved.get("converterVersion") == converter_version):
                return {
                    **saved,
                    "sceneUrl": scene_file.resolve().as_uri(),
                    "cacheHit": True,
                }
        except (OSError, ValueError, json.JSONDecodeError):
            pass

    obj_path = cache / "cockpit.obj"
    mesh_stats = export_obj(graph["parts"], obj_path, cockpit_only_root=True, texture_overrides=graph.get("texture_overrides", {}))
    balsam = Path(PySide6.__file__).resolve().parent / "balsam"
    if not balsam.is_file():
        raise RuntimeError(f"Qt Quick 3D Balsam converter not found: {balsam}")
    command = [
        str(balsam),
        "--outputPath", str(cache),
        "--removeRedundantMaterials",
        str(obj_path),
    ]
    completed = subprocess.run(
        command,
        capture_output=True,
        text=True,
        timeout=120,
        env={
            **os.environ,
            "QT_QUICK_BACKEND": "software",
            "QT_QPA_PLATFORM": "offscreen",
        },
    )
    if completed.returncode != 0 or not scene_file.is_file():
        detail = (completed.stderr or completed.stdout)[-4000:]
        raise RuntimeError(f"Qt Quick 3D asset conversion failed: {detail}")
    editable_counts = _wrap_editable_cockpit_parts(scene_file, graph)
    camera_frame = _cockpit_camera_frame(obj_path, graph)

    result = {
        "signature": graph["signature"],
        "converterVersion": converter_version,
        "sceneUrl": scene_file.resolve().as_uri(),
        "scenePath": str(scene_file),
        "objPath": str(obj_path),
        "modelCount": graph["model_count"],
        "meshPartCount": len(graph["parts"]),
        "editablePartCount": editable_counts["editablePartCount"],
        "modelNodeCount": editable_counts["modelNodeCount"],
        "objectCount": mesh_stats["object_count"],
        "faceCount": mesh_stats["face_count"],
        "cameraFrame": camera_frame,
        "materialCount": mesh_stats["material_count"],
        "textureCount": len(mesh_stats["textures"]),
        "textures": mesh_stats["textures"],
        "warnings": graph["warnings"],
        "cacheHit": False,
    }
    manifest.write_text(json.dumps(result, indent=2), encoding="utf-8")
    return result
