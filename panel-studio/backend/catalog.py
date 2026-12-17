"""Index actual FlightGear XML instrument definitions into a reusable catalogue."""
from __future__ import annotations

from pathlib import Path
import os
import xml.etree.ElementTree as ET

MAX_CATALOG_ITEMS = 4000
MAX_XML_BYTES = 2 * 1024 * 1024


def _tag(node):
    return node.tag.rsplit("}", 1)[-1].lower()


def _text(parent, name, default=""):
    node = next((child for child in list(parent) if _tag(child) == name.lower()), None)
    return (node.text or "").strip() if node is not None else default


def _number(parent, name, default=128):
    try:
        return float(_text(parent, name, str(default)))
    except (TypeError, ValueError):
        return float(default)


def _candidate_instrument_dirs(search_roots, selected_aircraft=None):
    dirs = set()

    def add(path):
        try:
            if path.is_dir():
                dirs.add(path.resolve())
        except OSError:
            pass

    # Explicit FG_ROOT is the most reliable source for the base instrument catalogue.
    fg_roots = []
    for value in (
        os.environ.get("FG_ROOT"),
        "/usr/share/games/flightgear",
        "/usr/share/flightgear",
        "/usr/local/share/flightgear",
    ):
        if value and Path(value).is_dir():
            fg_roots.append(Path(value).resolve())

    for fg_root in fg_roots:
        add(fg_root / "Aircraft" / "Instruments")
        add(fg_root / "Aircraft" / "Generic" / "Instruments")
        add(fg_root / "Instruments")

    # Search roots can be a FlightGear FG_ROOT, an Aircraft data directory, or a custom folder.
    for value in search_roots or []:
        base = Path(value).expanduser()
        if not base.is_dir():
            continue
        add(base / "Instruments")
        add(base / "Aircraft" / "Instruments")
        add(base / "Aircraft" / "Generic" / "Instruments")
        if base.name.lower() == "aircraft":
            add(base / "Instruments")
            add(base / "Generic" / "Instruments")
            try:
                for child in base.iterdir():
                    if child.is_dir():
                        add(child / "Instruments")
                        add(child / "Models" / "Instruments")
            except OSError:
                pass

    if selected_aircraft:
        aircraft = Path(selected_aircraft).expanduser()
        add(aircraft / "Instruments")
        add(aircraft / "Models" / "Instruments")
        # Some aircraft keep panels/instruments below deeply nested model folders.
        try:
            for current, names, _files in os.walk(aircraft, followlinks=False):
                names[:] = [n for n in names if n not in {".git", "__pycache__", "Liveries"} and not n.startswith(".")]
                for dirname in names:
                    if dirname.lower() == "instruments":
                        add(Path(current) / dirname)
        except OSError:
            pass

    return sorted(dirs, key=lambda p: str(p).lower())


def _index_one(path: Path, scope_hint: str):
    try:
        if path.stat().st_size > MAX_XML_BYTES:
            return None
        root = ET.parse(path).getroot()
    except (OSError, PermissionError, ET.ParseError, ValueError):
        return None

    layers = next((node for node in list(root) if _tag(node) == "layers"), None)
    if layers is None:
        return None

    layer_nodes = [node for node in list(layers) if _tag(node) == "layer"]
    if not layer_nodes:
        return None

    name = _text(root, "name", "") or path.stem.replace("_", " ").replace("-", " ").title()
    width = _number(root, "w-base", 128)
    height = _number(root, "h-base", 128)

    layer_types = []
    texture_paths = []
    property_paths = []
    transform_types = []
    switches = 0
    text_layers = 0
    actions_node = next((node for node in list(root) if _tag(node) == "actions"), None)
    action_count = len([node for node in list(actions_node) if _tag(node) == "action"]) if actions_node is not None else 0

    for layer in layer_nodes:
        ltype = _text(layer, "type", "texture").lower() or "texture"
        layer_types.append(ltype)
        if ltype == "switch":
            switches += 1
        if ltype == "text":
            text_layers += 1
        if ltype in {"switch", "text"}:
            for child in list(layer):
                if _tag(child) in {"layer1", "layer2", "layer3", "layer4"}:
                    child_type = _text(child, "type", "texture").lower()
                    if child_type == "text":
                        text_layers += 1
                    texture = next((n for n in list(child) if _tag(n) == "texture"), None)
                    if texture is not None:
                        value = _text(texture, "path", "")
                        if value:
                            texture_paths.append(value)
        texture = next((node for node in list(layer) if _tag(node) == "texture"), None)
        if texture is not None:
            texture_path = _text(texture, "path", "")
            if texture_path:
                texture_paths.append(texture_path)
        for node in layer.iter():
            if _tag(node) == "property":
                value = (node.text or "").strip() or node.attrib.get("alias", "").strip()
                if value.startswith("/"):
                    property_paths.append(value)
            if _tag(node) == "transformation":
                transform_types.append(_text(node, "type", "unknown"))

    for node in root.iter():
        if _tag(node) == "property":
            value = (node.text or "").strip() or node.attrib.get("alias", "").strip()
            if value.startswith("/"):
                property_paths.append(value)

    try:
        stat = path.stat()
        relative_id = str(path.resolve())
    except OSError:
        return None

    parent = path.parent
    is_shared = (
        parent.name.lower() == "instruments"
        and (
            parent.parent.name.lower() == "aircraft"
            or parent.parent.parent.name.lower() == "aircraft"
        )
    )
    scope = "FlightGear shared" if is_shared else (scope_hint or "Aircraft local")

    return {
        "id": relative_id,
        "name": name,
        "path": relative_id,
        "folder": str(path.parent),
        "scope": scope,
        "width": width,
        "height": height,
        "layerCount": len(layer_nodes),
        "textureCount": len(texture_paths),
        "textLayerCount": text_layers,
        "switchCount": switches,
        "actionCount": action_count,
        "texturePaths": list(dict.fromkeys(texture_paths)),
        "propertyPaths": list(dict.fromkeys(property_paths)),
        "transformTypes": list(dict.fromkeys(transform_types)),
        "previewUrl": "",
        "renderStatus": "Not rendered",
        "fileSize": stat.st_size,
    }


def build_instrument_catalog(search_roots, selected_aircraft=None):
    directories = _candidate_instrument_dirs(search_roots, selected_aircraft)
    result = {}
    for directory in directories:
        try:
            files = sorted(directory.glob("*.xml"), key=lambda p: p.name.lower())
        except OSError:
            continue
        for path in files:
            item = _index_one(path, "Aircraft local")
            if item:
                result[item["id"]] = item
                if len(result) >= MAX_CATALOG_ITEMS:
                    break
        if len(result) >= MAX_CATALOG_ITEMS:
            break
    return sorted(result.values(), key=lambda item: (item["name"].lower(), item["path"].lower()))
