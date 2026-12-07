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
import subprocess
import shutil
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
        try:
            root = ET.parse(set_file).getroot()
        except (OSError, ET.ParseError):
            continue
        sim = _child(root, "sim") or root
        model = _child(sim, "model")
        model_ref = _text(model, "path") if model is not None else ""
        model_path = resolve_fg_path(model_ref, set_file, aircraft, fg_root)
        if not model_path:
            continue
        description = _text(sim, "description", set_file.stem)
        profiles.append({
            "id": str(set_file.resolve()),
            "name": description,
            "setFile": str(set_file.resolve()),
            "modelFile": str(model_path),
            "modelReference": model_ref,
            "primary": _text(sim, "primary-set", "false").lower() in {"true", "1", "yes"},
        })
    return profiles


def _profile_options(set_file: Path):
    options = {}
    current = set_file
    seen = set()
    while current.is_file() and current not in seen:
        seen.add(current)
        try:
            root = ET.parse(current).getroot()
        except (OSError, ET.ParseError):
            break
        option_node = _child(root, "options")
        if option_node is not None:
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
    return options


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
    profile_root = _merge_model_tree(model_root)
    model_count = 0

    def add_ac(path: Path, rot, pos, label, root_filter=False):
        if not path.is_file():
            warnings.append(f"Missing AC3D geometry: {path}")
            return
        parts.append({
            "path": str(path),
            "rotation": [0.0, 0.0, 0.0],
            "rotation_matrix": [list(row) for row in rot],
            "offset": list(pos),
            "root_filter": bool(root_filter),
            "label": label,
        })

    def walk_xml(xml_path: Path, parent_rot, parent_pos, depth=0, root_model=False):
        nonlocal model_count
        if depth > 18:
            warnings.append(f"Model include depth exceeded at {xml_path}")
            return
        key = (str(xml_path.resolve()), tuple(round(v, 5) for v in parent_pos))
        if key in visited:
            return
        visited.add(key)
        root = _merge_model_tree(xml_path)
        model_scale = _model_scales(root)
        base_path = _text(root, "path")
        if base_path:
            resolved = resolve_fg_path(base_path, xml_path, aircraft, fg_root)
            if resolved and resolved.suffix.lower() == ".ac":
                add_ac(resolved, parent_rot, parent_pos, xml_path.stem, root_filter=root_model)
            elif resolved and resolved.suffix.lower() == ".xml":
                walk_xml(resolved, parent_rot, parent_pos, depth + 1, root_model=False)
            elif resolved:
                warnings.append(f"Unsupported model geometry type: {resolved.suffix} ({resolved})")
            else:
                warnings.append(f"Model path not found: {base_path} in {xml_path}")

        for model_node in [n for n in list(root) if _tag(n) == "model"]:
            if _false_condition(model_node):
                continue
            name = _text(model_node, "name", "unnamed model")
            reference = _text(model_node, "path")
            if not reference:
                continue
            scale = model_scale.get(name, (1.0, 1.0, 1.0))
            child_rot, child_pos = _transform_child(parent_rot, parent_pos, model_node, scale)
            resolved = resolve_fg_path(reference, xml_path, aircraft, fg_root)
            model_count += 1
            condition = _condition_summary(model_node)
            inventory.append({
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
            })
            if not resolved:
                warnings.append(f"Model reference not found: {reference} in {xml_path}")
                continue
            if resolved.suffix.lower() == ".ac":
                add_ac(resolved, child_rot, child_pos, name, root_filter=False)
            elif resolved.suffix.lower() == ".xml":
                walk_xml(resolved, child_rot, child_pos, depth + 1, root_model=False)

    identity = ((1,0,0),(0,1,0),(0,0,1))
    walk_xml(model_root, identity, (0.0, 0.0, 0.0), 0, root_model=True)
    fingerprint_files = {set_file, model_root}
    fingerprint_files.update(Path(p["path"]) for p in parts)
    fingerprint = hashlib.sha256()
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
        "warnings": list(dict.fromkeys(warnings)),
        "model_count": len(inventory),
        "mesh_part_count": len(parts),
        "signature": fingerprint.hexdigest(),
    }


def render_cockpit_preview(graph: dict, output_root: str | None = None):
    """Build a cached Qt Quick 3D scene; the display is rendered by the GPU in-app."""
    import PySide6

    root = Path(output_root).expanduser().resolve() if output_root else (
        Path.home() / ".cache" / "panel-studio" / "cockpit3d"
    )
    converter_version = "qtquick3d-balsam-r2"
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
    mesh_stats = export_obj(graph["parts"], obj_path, cockpit_only_root=True)
    balsam = Path(PySide6.__file__).resolve().parent / "balsam"
    if not balsam.is_file():
        raise RuntimeError(f"Qt Quick 3D Balsam converter not found: {balsam}")
    command = [
        str(balsam),
        "--outputPath", str(cache),
        "--optimizeGraph",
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

    result = {
        "signature": graph["signature"],
        "converterVersion": converter_version,
        "sceneUrl": scene_file.resolve().as_uri(),
        "scenePath": str(scene_file),
        "objPath": str(obj_path),
        "modelCount": graph["model_count"],
        "meshPartCount": len(graph["parts"]),
        "objectCount": mesh_stats["object_count"],
        "faceCount": mesh_stats["face_count"],
        "materialCount": mesh_stats["material_count"],
        "textureCount": len(mesh_stats["textures"]),
        "textures": mesh_stats["textures"],
        "warnings": graph["warnings"],
        "cacheHit": False,
    }
    manifest.write_text(json.dumps(result, indent=2), encoding="utf-8")
    return result
