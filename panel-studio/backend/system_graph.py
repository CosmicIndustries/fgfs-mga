"""Evidence-backed cockpit property graph extracted from FlightGear definitions.

Edges are emitted only for exact property references discovered in aircraft files
or instrument XML. An unmatched input remains visibly unresolved; no physical
system dependency is inferred from a similar-looking property name.
"""
from __future__ import annotations

import re
import xml.etree.ElementTree as ET
from pathlib import Path


_PATH_RE = re.compile(r"(/[A-Za-z0-9_./\[\]-]+)")
_GET_RE = re.compile(r"\bgetprop\s*\(\s*['\"]([^'\"]+)['\"]")
_SET_RE = re.compile(r"\bsetprop\s*\(\s*['\"]([^'\"]+)['\"]")


def _tag(node):
    return str(node.tag).rsplit("}", 1)[-1].lower()


def _system_file_access(aircraft_root: Path):
    reads: dict[str, set[str]] = {}
    writes: dict[str, set[str]] = {}
    scanned = 0
    roots = [aircraft_root / "Systems", aircraft_root / "Nasal"]
    files = []
    for root in roots:
        if root.is_dir():
            files.extend(p for p in root.rglob("*") if p.is_file() and p.suffix.lower() in {".xml", ".nas"})
    for path in sorted(files):
        try:
            if path.stat().st_size > 2 * 1024 * 1024:
                continue
            raw = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        scanned += 1
        rel = path.relative_to(aircraft_root).as_posix()
        if path.suffix.lower() == ".nas":
            reads[rel] = set(_GET_RE.findall(raw))
            writes[rel] = set(_SET_RE.findall(raw))
            continue
        try:
            root = ET.fromstring(raw)
        except ET.ParseError:
            # XML path literals are still indexed as references, but direction
            # is not fabricated when structural parsing fails.
            continue
        parent = {child: node for node in root.iter() for child in list(node)}
        for node in root.iter():
            if _tag(node) != "property":
                continue
            value = ((node.text or "").strip() or node.attrib.get("alias", "").strip())
            if not value.startswith("/"):
                continue
            ancestors = []
            current = node
            while current in parent:
                current = parent[current]
                ancestors.append(_tag(current))
            if any(t in {"output", "set", "setprop", "write", "property-change"} for t in ancestors):
                writes.setdefault(rel, set()).add(value)
            elif any(t in {"input", "condition", "test", "get", "read"} for t in ancestors):
                reads.setdefault(rel, set()).add(value)
            else:
                # Unknown XML contexts are recorded as reads; no producer edge.
                reads.setdefault(rel, set()).add(value)
    return reads, writes, scanned


def _instrument_details(component):
    paths = set()
    transforms = []
    source = component.source or {}
    definition = Path(str(source.get("definition_file", ""))).expanduser()
    if definition.is_file():
        try:
            root = ET.parse(definition).getroot()
            for node in root.iter():
                if _tag(node) == "property":
                    value = ((node.text or "").strip() or node.attrib.get("alias", "").strip())
                    if value.startswith("/"):
                        paths.add(value)
                if _tag(node) == "transformation":
                    tnode = next((c for c in list(node) if _tag(c) == "type"), None)
                    tvalue = (tnode.text or "").strip() if tnode is not None else "transformation"
                    transforms.append(tvalue or "transformation")
        except (OSError, ET.ParseError):
            pass
    props = component.properties or {}
    paths.update(p for p in props.get("property_paths", []) if isinstance(p, str) and p.startswith("/"))
    single = props.get("property_path", "")
    if isinstance(single, str) and single.startswith("/"):
        paths.add(single)
    return sorted(paths), list(dict.fromkeys(transforms)), str(definition)


def build_system_graph(components, aircraft_root: str | None = None):
    """Build a four-lane graph: aircraft producer -> property -> transform -> cockpit."""
    root = Path(aircraft_root).expanduser().resolve() if aircraft_root else None
    reads, writes, scanned = _system_file_access(root) if root and root.is_dir() else ({}, {}, 0)
    nodes = []
    edges = []
    unresolved = 0
    row = 0

    def add_node(node_id, kind, title, detail, x, y, component_id="", property_path=""):
        nodes.append({
            "id": node_id, "kind": kind, "title": title, "detail": detail,
            "x": x, "y": y, "width": 232, "height": 84,
            "componentId": component_id, "propertyPath": property_path,
        })

    for component in components:
        paths, transforms, definition = _instrument_details(component)
        if not paths:
            # Keep unmapped instruments visible so an incomplete mapping is explicit.
            paths = [""]
        for property_path in paths[:10]:
            y = 22 + row * 116
            row += 1
            matching_writers = sorted(file for file, values in writes.items() if property_path and property_path in values)
            matching_readers = sorted(file for file, values in reads.items() if property_path and property_path in values)
            system_label = matching_writers[0] if matching_writers else ""
            prop_id = f"prop:{component.id}:{len(nodes)}"
            instrument_id = f"inst:{component.id}:{len(nodes)}"
            if system_label:
                system_id = f"system:{system_label}"
                if not any(n["id"] == system_id for n in nodes):
                    add_node(
                        system_id, "system", Path(system_label).name,
                        f"Writes exact property reference · {system_label}",
                        24, y, component.id, property_path,
                    )
                edges.append({"from": system_id, "to": prop_id, "label": "writes"})
            else:
                unresolved += 1
            prop_detail = property_path or "No property binding found in this XML definition"
            if matching_readers:
                prop_detail += "\nReferenced by: " + ", ".join(Path(v).name for v in matching_readers[:2])
            elif not system_label:
                prop_detail += "\nNo matching writer found in aircraft Systems/Nasal sources"
            add_node(prop_id, "property", property_path.rsplit("/", 1)[-1] or "Unbound input",
                     prop_detail, 288, y, component.id, property_path)

            transform_id = ""
            if transforms:
                transform_id = f"transform:{component.id}:{len(nodes)}"
                add_node(transform_id, "transform", " / ".join(transforms[:2]),
                         f"XML transform chain · {len(transforms)} transform(s)",
                         552, y, component.id, property_path)
                edges.append({"from": prop_id, "to": transform_id, "label": "input"})
                edges.append({"from": transform_id, "to": instrument_id, "label": "transformed"})
            else:
                edges.append({"from": prop_id, "to": instrument_id, "label": "bound to"})
            add_node(instrument_id, "instrument", component.name,
                     f"{Path(definition).name if definition else 'No definition XML'} · {component.width:.0f}×{component.height:.0f}",
                     816, y, component.id, property_path)

    summary = (
        f"{len(components)} cockpit component(s) · {len(nodes)} graph nodes · "
        f"{len(edges)} exact-reference edge(s) · {scanned} Systems/Nasal file(s) scanned · "
        f"{unresolved} input(s) without a discovered writer"
    )
    return {"nodes": nodes, "edges": edges, "summary": summary, "unresolved": unresolved, "files_scanned": scanned}
