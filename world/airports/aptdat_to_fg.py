#!/usr/bin/env python3
"""Turn one airport's apt.dat entry (X-Plane 1100/1200 format) into FlightGear airport data.

    python3 aptdat_to_fg.py SOURCE.apt.dat ICAO OUT_SCENERY_DIR

writes, under OUT_SCENERY_DIR (a folder to put first in FlightGear's --fg-scenery list):

    Airports/I/C/A/ICAO.groundnet.xml   taxi network (1201/1202/1204 rows) and parking (1300 rows)
    Airports/I/C/A/ICAO.twr.xml         tower eye point (row 14), when the entry has one
    NavData/apt/fgfs-mga-ICAO.dat       the airport entry itself, so FlightGear uses its runways and
                                        radio frequencies in place of the older copy in fgdata

Each parking spot is joined to the nearest taxiway (not runway) segment; a new node is put on the
segment where the spot meets it, unless an existing node is within JOIN_SNAP_M. Taxiway nodes at the
end of a segment that leads onto a runway become hold points ("normal"). Every gateway edge is
written in both directions unless it is one-way.

Standard library only (no numpy), so it runs on the board as is. fgfs-mga, GPL-2.0-or-later.
"""
from __future__ import annotations

import gzip
import math
import sys
from dataclasses import dataclass, field
from pathlib import Path
from xml.sax.saxutils import quoteattr

EARTH_R = 6371008.8
JOIN_SNAP_M = 6.0          # reuse a taxi node this close to where a parking spot meets the taxiway
PARKING_RADIUS_M = 12.0    # tie-downs: singles and light twins up to ~24 m span
NODE_OFFSET = 100          # taxi node indices start here; parking spots use 0..NODE_OFFSET-1

# Radio rows left out of an airport's FlightGear entry, and why. Red Griffin ATC (2.3.0) takes any
# approach/departure row of an airport as that airport's own controller: it then sends every arrival
# there first and its tower refuses to clear anyone who called the tower directly ("You are not
# approved in this CTR"). With no such row its tower handles the whole arrival, as a real Class D
# tower does for VFR traffic. Bench test: tests/bench/check-rgatc.sh (2026-12-31).
LEAVE_OUT_ROWS = {
    # Atlanta Approach/Departure (119.60, 124.20) is the en-route radar facility for IFR and flight
    # following, not part of Heart of Georgia; VFR pattern and arrival traffic talks to the tower.
    "KEZM": {"1055", "1056"},
}

# Taxiway names checked against the FAA airport diagram. The Gateway's taxi network can name pavement the
# FAA leaves unnamed; ATC add-ons then read out a taxiway that no controller would say. Old name -> new
# name ("" = unnamed). KEZM: FAA diagram AL-5469, cycle 2613 (SE-4, 24 DEC 2026 to 21 JAN 2027) names
# A to H only; the Gateway's "I" is the unnamed apron connector from B to the tower ramp north of E.
# Positions of A and B matched the diagram within about 2 m (measured on the chart, 1.27 m per pixel).
TAXIWAY_NAMES = {
    "KEZM": {"I": ""},
}


def rename_taxiways(entry: list[str], icao: str) -> list[str]:
    names = TAXIWAY_NAMES.get(icao, {})
    out = []
    for ln in entry:
        f = ln.split()
        if f[:1] == ["1202"] and len(f) > 5 and " ".join(f[5:]) in names:
            ln = " ".join(f[:5] + ([names[" ".join(f[5:])]] if names[" ".join(f[5:])] else []))
        out.append(ln)
    return out


@dataclass
class Node:
    index: int
    lat: float
    lon: float
    name: str = ""
    on_runway: bool = False
    hold: str = "none"


@dataclass
class Edge:
    a: int
    b: int
    twoway: bool
    kind: str          # runway | taxiway
    name: str
    flags: list = field(default_factory=list)   # 1204 rows: departure/arrival/ils RWYS


@dataclass
class Parking:
    index: int
    lat: float
    lon: float
    heading: float
    name: str
    types: str


@dataclass
class Airport:
    icao: str
    name: str
    elev_ft: float
    lines: list
    nodes: dict
    edges: list
    parkings: list
    tower: tuple | None


def read_lines(path: Path) -> list[str]:
    raw = path.read_bytes()
    if raw[:2] == b"\x1f\x8b":
        raw = gzip.decompress(raw)
    return raw.decode("latin-1").splitlines()


def airport_entry(lines: list[str], icao: str) -> list[str]:
    """The lines of ICAO's entry, from its row 1/16/17 up to the next airport or 99."""
    out, inside = [], False
    for ln in lines:
        f = ln.split()
        if f and f[0] in ("1", "16", "17") and len(f) >= 5:
            if inside:
                break
            inside = f[4] == icao
        elif f and f[0] == "99":
            if inside:
                break
        if inside and ln.strip():
            out.append(ln.rstrip())
    if not out:
        raise SystemExit(f"{icao} not found")
    return out


def parse(entry: list[str], icao: str) -> Airport:
    head = entry[0].split()
    ap = Airport(icao, " ".join(head[5:]), float(head[1]), entry, {}, [], [], None)
    last_edge = None
    for ln in entry[1:]:
        f = ln.split()
        code = f[0]
        if code == "1201":   # lat lon usage index name...
            idx = int(f[4])
            ap.nodes[idx] = Node(idx, float(f[1]), float(f[2]), " ".join(f[5:]))
        elif code == "1202":  # a b oneway|twoway runway|taxiway[_X] name
            kind = "runway" if f[4] == "runway" else "taxiway"
            last_edge = Edge(int(f[1]), int(f[2]), f[3] == "twoway", kind, " ".join(f[5:]))
            ap.edges.append(last_edge)
        elif code == "1204" and last_edge is not None:
            last_edge.flags.append((f[1], f[2] if len(f) > 2 else ""))
        elif code == "1300":  # lat lon heading type aircraft name...
            ap.parkings.append(Parking(len(ap.parkings), float(f[1]), float(f[2]),
                                       float(f[3]) % 360.0, " ".join(f[6:]), f[5]))
        elif code == "14":
            ap.tower = (float(f[1]), float(f[2]), float(f[3]))
        if code != "1204":
            last_edge = last_edge if code == "1202" else None
    if len(ap.parkings) > NODE_OFFSET:
        raise SystemExit("too many parking spots for NODE_OFFSET")
    return ap


# ---------------------------------------------------------------- geometry (local flat frame, metres)
def to_xy(lat: float, lon: float, lat0: float, lon0: float) -> tuple[float, float]:
    x = math.radians(lon - lon0) * EARTH_R * math.cos(math.radians(lat0))
    y = math.radians(lat - lat0) * EARTH_R
    return x, y


def from_xy(x: float, y: float, lat0: float, lon0: float) -> tuple[float, float]:
    lat = lat0 + math.degrees(y / EARTH_R)
    lon = lon0 + math.degrees(x / (EARTH_R * math.cos(math.radians(lat0))))
    return lat, lon


def dist_m(lat1, lon1, lat2, lon2) -> float:
    x, y = to_xy(lat2, lon2, lat1, lon1)
    return math.hypot(x, y)


def project(px, py, ax, ay, bx, by):
    """(t, qx, qy, d): closest point on segment AB to P."""
    dx, dy = bx - ax, by - ay
    L2 = dx * dx + dy * dy
    t = 0.0 if L2 == 0 else max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / L2))
    qx, qy = ax + t * dx, ay + t * dy
    return t, qx, qy, math.hypot(px - qx, py - qy)


# ---------------------------------------------------------------- network
def build_network(ap: Airport):
    """Renumber nodes, mark runways and hold points, join parking. Returns (nodes, arcs, joins)."""
    lat0 = sum(n.lat for n in ap.nodes.values()) / len(ap.nodes)
    lon0 = sum(n.lon for n in ap.nodes.values()) / len(ap.nodes)
    nodes = {NODE_OFFSET + i: Node(NODE_OFFSET + i, n.lat, n.lon, n.name)
             for i, n in sorted(ap.nodes.items())}
    edges = [Edge(NODE_OFFSET + e.a, NODE_OFFSET + e.b, e.twoway, e.kind, e.name, list(e.flags))
             for e in ap.edges]
    for e in edges:
        if e.kind == "runway":
            nodes[e.a].on_runway = nodes[e.b].on_runway = True
    # A taxiway node that touches a runway node is where you stop short of the runway.
    for e in edges:
        if e.kind != "taxiway":
            continue
        for here, there in ((e.a, e.b), (e.b, e.a)):
            if nodes[there].on_runway and not nodes[here].on_runway:
                nodes[here].hold = "normal"

    joins = []
    next_index = max(nodes) + 1
    for p in ap.parkings:
        px, py = to_xy(p.lat, p.lon, lat0, lon0)
        best = None
        for ei, e in enumerate(edges):
            if e.kind != "taxiway":
                continue
            a, b = nodes[e.a], nodes[e.b]
            ax, ay = to_xy(a.lat, a.lon, lat0, lon0)
            bx, by = to_xy(b.lat, b.lon, lat0, lon0)
            t, qx, qy, d = project(px, py, ax, ay, bx, by)
            if best is None or d < best[0]:
                best = (d, ei, t, qx, qy)
        d, ei, t, qx, qy = best
        e = edges[ei]
        a, b = nodes[e.a], nodes[e.b]
        qlat, qlon = from_xy(qx, qy, lat0, lon0)
        if dist_m(qlat, qlon, a.lat, a.lon) <= JOIN_SNAP_M:
            target = e.a
        elif dist_m(qlat, qlon, b.lat, b.lon) <= JOIN_SNAP_M:
            target = e.b
        else:   # split the segment at the meeting point
            target = next_index
            next_index += 1
            nodes[target] = Node(target, qlat, qlon, f"{e.name} at {p.name}")
            edges[ei] = Edge(e.a, target, e.twoway, e.kind, e.name, list(e.flags))
            edges.append(Edge(target, e.b, e.twoway, e.kind, e.name, list(e.flags)))
        joins.append((p.index, target, d))

    arcs = []
    seen = set()

    def add(a, b, name, pushback=False):
        if (a, b) not in seen and a != b:
            seen.add((a, b))
            arcs.append((a, b, name, pushback))

    for e in edges:
        label = e.name if e.kind == "taxiway" else f"runway {e.name}"
        add(e.a, e.b, label)
        if e.twoway:
            add(e.b, e.a, label)
    for pidx, target, _ in joins:
        add(pidx, target, "parking")
        add(target, pidx, "parking")
    return nodes, arcs, joins


# ---------------------------------------------------------------- writers
def fg_lat(v: float) -> str:
    return f"{'N' if v >= 0 else 'S'}{int(abs(v))} {(abs(v) - int(abs(v))) * 60:.6f}"


def fg_lon(v: float) -> str:
    return f"{'E' if v >= 0 else 'W'}{int(abs(v))} {(abs(v) - int(abs(v))) * 60:.6f}"


def frequencies(entry: list[str]) -> dict:
    names = {"1050": "AWOS", "1051": "UNICOM", "1052": "CLEARANCE", "1053": "GROUND",
             "1054": "TOWER", "1055": "APPROACH", "1056": "DEPARTURE"}
    out = {}
    for ln in entry:
        f = ln.split()
        if f and f[0] in names:
            out.setdefault(names[f[0]], []).append(int(f[1]) // 10)   # groundnet: tens of kHz
    return out


def groundnet_xml(ap: Airport, nodes, arcs, source_note: str) -> str:
    o = ['<?xml version="1.0"?>',
         f"<!-- {ap.icao} {ap.name}: ground network for FlightGear, made by fgfs-mga",
         f"     world/airports/aptdat_to_fg.py from {source_note}. GPL-2.0-or-later. -->",
         "<groundnet>", "  <version>1</version>", "  <frequencies>"]
    for k, vals in frequencies(ap.lines).items():
        for v in vals:
            o.append(f"    <{k}>{v}</{k}>")
    o.append("  </frequencies>")
    o.append("  <parkingList>")
    for p in ap.parkings:
        o.append(f'    <Parking index="{p.index}" type="ga" name={quoteattr(p.name)} '
                 f'lat="{fg_lat(p.lat)}" lon="{fg_lon(p.lon)}" heading="{p.heading:.1f}" '
                 f'radius="{PARKING_RADIUS_M:.0f}" airlineCodes="" pushBackRoute="None"/>')
    o.append("  </parkingList>")
    o.append("  <TaxiNodes>")
    for i in sorted(nodes):
        n = nodes[i]
        o.append(f'    <node index="{i}" lat="{fg_lat(n.lat)}" lon="{fg_lon(n.lon)}" '
                 f'isOnRunway="{1 if n.on_runway else 0}" holdPointType="{n.hold}"/>')
    o.append("  </TaxiNodes>")
    o.append("  <TaxiWaySegments>")
    for a, b, name, push in arcs:
        o.append(f'    <arc begin="{a}" end="{b}" isPushBackRoute="{1 if push else 0}" name={quoteattr(name)}/>')
    o.append("  </TaxiWaySegments>")
    o.append("</groundnet>")
    return "\n".join(o) + "\n"


def twr_xml(ap: Airport) -> str | None:
    if not ap.tower:
        return None
    lat, lon, h_ft = ap.tower
    return ("<?xml version=\"1.0\"?>\n<PropertyList>\n  <tower>\n    <twr>\n"
            f"      <lon type=\"double\">{lon:.8f}</lon>\n      <lat type=\"double\">{lat:.8f}</lat>\n"
            f"      <elev-m type=\"double\">{h_ft * 0.3048:.1f}</elev-m>\n"
            "    </twr>\n  </tower>\n</PropertyList>\n")


def write_all(src: Path, icao: str, out: Path) -> dict:
    lines = read_lines(src)
    entry = [ln for ln in airport_entry(lines, icao)
             if ln.split()[:1] and ln.split()[0] not in LEAVE_OUT_ROWS.get(icao, set())]
    entry = rename_taxiways(entry, icao)
    ap = parse(entry, icao)
    nodes, arcs, joins = build_network(ap)
    sub = out / "Airports" / icao[0] / icao[1] / icao[2]
    sub.mkdir(parents=True, exist_ok=True)
    (sub / f"{icao}.groundnet.xml").write_text(groundnet_xml(ap, nodes, arcs, src.name))
    twr = twr_xml(ap)
    if twr:
        (sub / f"{icao}.twr.xml").write_text(twr)
    nav = out / "NavData" / "apt"
    nav.mkdir(parents=True, exist_ok=True)
    version = next((l for l in lines[1:3] if l.strip()), "1200 Version")
    (nav / f"fgfs-mga-{icao}.dat").write_text(
        "I\n" + version.split()[0] + " Version - " + icao + " from the X-Plane Scenery Gateway "
        "(GPL-2.0-or-later), via FlightGear fgdata Airports/apt.dat.ws3.gz; fgfs-mga\n\n"
        + "\n".join(entry) + "\n\n99\n")
    return {"nodes": len(nodes), "arcs": len(arcs), "parkings": len(ap.parkings),
            "joins": [(ap.parkings[p].name, t, round(d, 1)) for p, t, d in joins]}


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    info = write_all(Path(sys.argv[1]), sys.argv[2].upper(), Path(sys.argv[3]))
    print(f"{sys.argv[2].upper()}: {info['nodes']} nodes, {info['arcs']} arcs, {info['parkings']} parking spots")
    for name, target, d in info["joins"]:
        print(f"  {name}: joined to node {target}, {d} m from the taxiway")
