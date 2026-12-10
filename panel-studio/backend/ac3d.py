"""Small read-only AC3D geometry reader and Wavefront OBJ exporter.

Supports the FlightGear AC3Db subset used by aircraft and instrument models:
world/poly/group objects, local transforms, vertices, materials, UVs and surfaces.
"""
from __future__ import annotations

import math
import re
import shlex
import hashlib
import shutil
from dataclasses import dataclass, field
from pathlib import Path


@dataclass
class Surface:
    flags: int
    material: int
    refs: list[tuple[int, float, float]] = field(default_factory=list)


@dataclass
class ACObject:
    kind: str = "poly"
    name: str = ""
    texture: str = ""
    location: tuple[float, float, float] = (0.0, 0.0, 0.0)
    rotation: tuple[float, ...] = ()
    vertices: list[tuple[float, float, float]] = field(default_factory=list)
    surfaces: list[Surface] = field(default_factory=list)
    children: list["ACObject"] = field(default_factory=list)


def _floats(raw, count=None):
    values = tuple(float(v) for v in raw.split())
    if count is not None and len(values) != count:
        raise ValueError(f"Expected {count} floats, got {len(values)}")
    return values


def _parse_material(line):
    parts = shlex.split(line)
    if len(parts) < 5:
        return {"name": f"material-{len(parts)}", "rgb": (1.0, 1.0, 1.0)}
    name = parts[1]
    def vector(key, default):
        try:
            idx = parts.index(key)
            return tuple(float(v) for v in parts[idx + 1:idx + 4])
        except (ValueError, IndexError):
            return default
    return {"name": name, "rgb": vector("rgb", (1.0, 1.0, 1.0))}


def parse_ac3d(path: str | Path):
    source = Path(path).expanduser().resolve()
    lines = source.read_text(encoding="utf-8", errors="replace").splitlines()
    if not lines or not lines[0].startswith("AC3D"):
        raise ValueError(f"Not an AC3D model: {source}")
    materials = []
    index = 1
    while index < len(lines) and lines[index].startswith("MATERIAL "):
        materials.append(_parse_material(lines[index]))
        index += 1

    def object_at(i):
        if i >= len(lines) or not lines[i].startswith("OBJECT "):
            raise ValueError(f"Expected OBJECT at line {i + 1} in {source}")
        node = ACObject(kind=lines[i].split(None, 1)[1].strip())
        i += 1
        while i < len(lines):
            line = lines[i].strip()
            i += 1
            if not line:
                continue
            if line.startswith("OBJECT "):
                # Child encountered without an explicit kids block.
                child, i = object_at(i - 1)
                node.children.append(child)
            elif line.startswith("name "):
                try: node.name = shlex.split(line)[1]
                except (ValueError, IndexError): node.name = line[5:].strip('"')
            elif line.startswith("texture "):
                try: node.texture = shlex.split(line)[1]
                except (ValueError, IndexError): node.texture = line[8:].strip('"')
            elif line.startswith("loc "):
                node.location = _floats(line[4:], 3)
            elif line.startswith("rot "):
                node.rotation = _floats(line[4:], 9)
            elif line.startswith("numvert "):
                count = int(line.split()[1])
                for _ in range(count):
                    if i >= len(lines): raise ValueError("Truncated AC3D vertices")
                    node.vertices.append(_floats(lines[i].strip(), 3))
                    i += 1
            elif line.startswith("numsurf "):
                count = int(line.split()[1])
                for _ in range(count):
                    if i >= len(lines) or not lines[i].strip().startswith("SURF "):
                        raise ValueError("Malformed AC3D surface")
                    flags = int(lines[i].strip().split()[1], 0)
                    i += 1
                    material = 0
                    refs = []
                    while i < len(lines):
                        item = lines[i].strip()
                        i += 1
                        if item.startswith("mat "):
                            material = int(item.split()[1])
                        elif item.startswith("refs "):
                            ref_count = int(item.split()[1])
                            for _ in range(ref_count):
                                if i >= len(lines): raise ValueError("Truncated AC3D surface refs")
                                vals = lines[i].split()
                                i += 1
                                if len(vals) < 3: raise ValueError("Malformed AC3D UV reference")
                                refs.append((int(vals[0]), float(vals[1]), float(vals[2])))
                            break
                    node.surfaces.append(Surface(flags, material, refs))
            elif line.startswith("kids "):
                count = int(line.split()[1])
                for _ in range(count):
                    child, i = object_at(i)
                    node.children.append(child)
                break
            elif line.startswith("data "):
                count = int(line.split()[1])
                # AC3D data payload is usually one following line; skip the stated
                # byte count across one or more source lines without treating it as fields.
                consumed = 0
                while i < len(lines) and consumed < count:
                    consumed += len(lines[i].encode("utf-8")) + 1
                    i += 1
            # crease, texrep, texoff, url, subdivision and unknown metadata
            # do not change the exported static mesh.
        return node, i

    root, _ = object_at(index)
    return root, materials


def _mat_identity(values):
    return (
        values[0][0] * values[1][1] - values[0][1] * values[1][0],
        values[0][0] * values[1][2] - values[0][2] * values[1][0],
        values[0][1] * values[1][2] - values[0][2] * values[1][1],
    )


def _rotation_matrix(raw):
    if len(raw) != 9:
        return ((1,0,0),(0,1,0),(0,0,1))
    return (raw[0:3], raw[3:6], raw[6:9])


def _mat_mul(a, b):
    return tuple(tuple(sum(a[r][k] * b[k][c] for k in range(3)) for c in range(3)) for r in range(3))


def _mat_vec(a, v):
    return tuple(sum(a[r][k] * v[k] for k in range(3)) for r in range(3))


def _local_matrix(node):
    r = _rotation_matrix(node.rotation)
    return r, node.location


def _compose(parent_r, parent_t, local_r, local_t):
    r = _mat_mul(parent_r, local_r)
    lt = _mat_vec(parent_r, local_t)
    t = tuple(parent_t[i] + lt[i] for i in range(3))
    return r, t


def _safe_name(value):
    return re.sub(r"[^A-Za-z0-9_.-]+", "_", value).strip("_") or "mesh"


def _texture_for_obj(texture_path: Path | None, output_dir: Path):
    """Copy/convert a texture beside the OBJ and return an unquoted relative MTL URI."""
    if texture_path is None or not texture_path.is_file():
        return ""
    try:
        source_path = texture_path
        key_stat = source_path.stat()
        key = hashlib.sha256(
            f"{source_path}:{key_stat.st_mtime_ns}:{key_stat.st_size}".encode()
        ).hexdigest()[:12]
        texture_dir = output_dir / "textures"
        texture_dir.mkdir(parents=True, exist_ok=True)
        suffix = source_path.suffix.lower()
        if suffix in {".rgb", ".rgba", ".sgi", ".bw", ".a"}:
            from PIL import Image
            suffix = ".png"
            target = texture_dir / f"{source_path.stem}-{key}{suffix}"
            if not target.is_file():
                with Image.open(source_path) as source:
                    source.convert("RGBA").save(target, format="PNG", optimize=True)
        else:
            target = texture_dir / f"{source_path.stem}-{key}{suffix}"
            if not target.is_file():
                shutil.copy2(source_path, target)
        return target.relative_to(output_dir).as_posix()
    except Exception:
        return ""


def export_obj(
    parts: list[dict],
    output_obj: str | Path,
    cockpit_only_root: bool = True,
    texture_overrides: dict[str, str] | None = None,
):
    """Flatten a list of {path, offset, rotation, root_filter} AC files to OBJ/MTL."""
    output = Path(output_obj).expanduser().resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    mtl_path = output.with_suffix(".mtl")
    obj_lines = [f"mtllib {mtl_path.name}", "o FlightGear_Cockpit"]
    mtl_blocks = {}
    vertex_base = 0
    uv_base = 0
    object_count = 0
    face_count = 0
    used_textures = set()
    texture_overrides = texture_overrides or {}
    bounds_min = [float("inf")] * 3
    bounds_max = [float("-inf")] * 3

    # Positive object-name filter for the aircraft's *root cockpit shell*.
    # This is intentionally broader than instruments: the panel substrate,
    # avionics bases, control levers, fasteners, door interiors and placard
    # geometry are all real cockpit surfaces and must not be dropped.
    include_terms = (
        "panel", "interior", "seat", "yoke", "window", "placard", "switch",
        "pedal", "console", "floor", "annun", "fuel", "rpm", "clock", "egt",
        "comp", "vsi", "asi", "alt", "g5", "gdu", "stec", "kap", "radio",
        "mags", "primer", "break", "trim", "throttle", "dme", "vor",
        "hsi", "adf", "pfd", "mfd", "bezel", "gma",
        "avionics", "lever", "case", "friction", "parkingbrake", "screw",
        "door", "cube", "plane.0", "circle.046", "circle.049",
        "circle.051", "circle.052", "circle.056",
    )

    for part in parts:
        ac_path = Path(part["path"]).expanduser().resolve()
        if not ac_path.is_file() or ac_path.suffix.lower() != ".ac":
            continue
        try:
            root, materials = parse_ac3d(ac_path)
        except (OSError, ValueError) as exc:
            continue
        offset = tuple(float(v) for v in part.get("offset", (0, 0, 0)))
        rotation_matrix = part.get("rotation_matrix")
        if rotation_matrix:
            parent_r = tuple(tuple(float(v) for v in row) for row in rotation_matrix)
        else:
            rotation = tuple(float(v) for v in part.get("rotation", (0, 0, 0)))
            rx, ry, rz = (math.radians(v) for v in rotation)
            cx, sx = math.cos(rx), math.sin(rx)
            cy, sy = math.cos(ry), math.sin(ry)
            cz, sz = math.cos(rz), math.sin(rz)
            parent_r = _mat_mul(((cz,-sz,0),(sz,cz,0),(0,0,1)),
                                _mat_mul(((cy,0,sy),(0,1,0),(-sy,0,cy)),
                                         ((1,0,0),(0,cx,-sx),(0,sx,cx))))
        parent_t = offset

        def walk(node, parent_rot, parent_pos, parent_name=""):
            nonlocal vertex_base, uv_base, object_count, face_count
            if not node.name and node.kind == "world":
                object_name = parent_name
            else:
                object_name = node.name or f"{ac_path.stem}_{object_count}"
            low = object_name.lower()
            if part.get("root_filter", False) and cockpit_only_root:
                if not any(term in low for term in include_terms):
                    # Still descend into child groups; they may contain cockpit parts.
                    pass
                else:
                    pass

            local_rot, local_pos = _local_matrix(node)
            total_rot, total_pos = _compose(parent_rot, parent_pos, local_rot, local_pos)
            allowed = True
            if part.get("root_filter", False) and cockpit_only_root:
                allowed = any(term in low for term in include_terms)
            if node.vertices and node.surfaces and allowed:
                override = texture_overrides.get(object_name, "")
                if override and Path(override).is_file():
                    texture_path = Path(override).expanduser().resolve()
                else:
                    texture_path = (ac_path.parent / node.texture).resolve() if node.texture else None
                if texture_path and not texture_path.is_file():
                    texture_path = None
                texture_for_mtl = _texture_for_obj(texture_path, output.parent)
                object_vertex_base = vertex_base
                for vertex in node.vertices:
                    transformed = _mat_vec(total_rot, vertex)
                    # Store geometry relative to its FlightGear model origin.
                    # The enclosing Quick 3D Node applies the model translation.
                    transformed = tuple(transformed[i] + total_pos[i] - offset[i] for i in range(3))
                    for axis in range(3):
                        bounds_min[axis] = min(bounds_min[axis], transformed[axis])
                        bounds_max[axis] = max(bounds_max[axis], transformed[axis])
                    obj_lines.append("v %.8f %.8f %.8f" % transformed)
                vertex_base += len(node.vertices)
                group_name = (
                    f"PS_{_safe_name(part.get('model_id', 'root-shell'))}_"
                    f"{_safe_name(part.get('id', 'part'))}__{_safe_name(object_name)}"
                )
                obj_lines.append(f"g {group_name}")
                for surface_index, surface in enumerate(node.surfaces):
                    if len(surface.refs) < 3:
                        continue
                    mat = materials[surface.material] if 0 <= surface.material < len(materials) else {"name":"default","rgb":(1,1,1)}
                    texture_key = texture_for_mtl
                    # The same AC3D material index can be rebound to different
                    # runtime textures by FlightGear XML (panel finish, livery,
                    # day/night state). Deduplicate by resolved texture, not by
                    # the source AC3D texture label, or the first one wins.
                    texture_identity = Path(texture_for_mtl).name if texture_for_mtl else mat["name"]
                    identity = f"m_{surface.material}_{_safe_name(texture_identity)}"
                    mtl_blocks.setdefault(identity, {
                        "name": identity, "rgb": mat.get("rgb", (1,1,1)), "texture": texture_key,
                    })
                    obj_lines.append(f"usemtl {identity}")
                    surface_uv_base = uv_base
                    for ref in surface.refs:
                        obj_lines.append("vt %.8f %.8f" % (ref[1], ref[2]))
                    indices = []
                    for idx, ref in enumerate(surface.refs):
                        v_index = object_vertex_base + ref[0] + 1
                        t_index = surface_uv_base + idx + 1
                        indices.append(f"{v_index}/{t_index}")
                    # Qt Quick 3D's Balsam OBJ importer can reject certain
                    # AC3D polygon groups (notably instrument needles) as an
                    # invalid primitive. Emit deterministic triangle fans:
                    # OBJ/Quick 3D handles triangles consistently, and UVs
                    # remain attached to their original vertex references.
                    for triangle_index in range(1, len(indices) - 1):
                        obj_lines.append(
                            "f " + " ".join(
                                (indices[0], indices[triangle_index], indices[triangle_index + 1])
                            )
                        )
                        face_count += 1
                    uv_base += len(surface.refs)
                object_count += 1
            for child in node.children:
                walk(child, total_rot, total_pos, object_name)

        walk(root, parent_r, parent_t)

    if not face_count:
        raise ValueError("No cockpit AC3D faces were found in the selected model profile")
    output.write_text("\n".join(obj_lines) + "\n", encoding="utf-8")
    mtl_lines = []
    for item in mtl_blocks.values():
        rgb = item["rgb"]
        mtl_lines.extend([f"newmtl {item['name']}", "Ka 0.15 0.15 0.15",
                          "Kd %.5f %.5f %.5f" % rgb, "Ks 0.12 0.12 0.12", "Ns 24.0"])
        if item["texture"]:
            mtl_lines.append(f'map_Kd {item["texture"]}')
        mtl_lines.append("")
        if item["texture"]:
            used_textures.add(item["texture"])
    mtl_path.write_text("\n".join(mtl_lines) + "\n", encoding="utf-8")
    return {
        "obj_path": str(output),
        "mtl_path": str(mtl_path),
        "object_count": object_count,
        "face_count": face_count,
        "material_count": len(mtl_blocks),
        "textures": sorted(used_textures),
        "bounds_min": bounds_min,
        "bounds_max": bounds_max,
    }
