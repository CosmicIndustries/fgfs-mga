"""Local, non-operational Garmin trainer assets and a G5 SVG state renderer.

The G5 renderer starts with the installed PA-28 FlightGear SVG, then updates
known FlightGear Canvas element IDs from G5.nas using the same units/ranges.
This is a training aid, not a certified instrument or avionics emulator.
"""
from __future__ import annotations

import base64
import copy
import hashlib
import json
import math
import os
import subprocess
import xml.etree.ElementTree as ET
from pathlib import Path


DEFAULT_G5_STATE = {
    "powered": True,
    "pitch": 2.0,
    "roll": -4.0,
    "airspeed": 78.0,
    "altitude": 3500.0,
    "heading": 274.0,
    "groundspeed": 74.0,
    "baro": 29.92,
    "slip": 0.0,
    "selectedAltitude": 4500.0,
    "verticalMode": "ALT",
    "lateralMode": "HDG",
    "autopilot": False,
}


def _file_url(path: Path) -> str:
    from PySide6.QtCore import QUrl
    return QUrl.fromLocalFile(str(path.resolve())).toString()


def discover_garmin_trainer_assets(aircraft_root: str = "", fg_root: str = "") -> dict:
    home = Path.home()
    aircraft = Path(aircraft_root).expanduser() if aircraft_root else home / ".fgfs" / "Aircraft"
    fg = Path(fg_root).expanduser() if fg_root else Path.home() / ".fgfs" / "fgdata_2024_1"

    def first_existing(*paths):
        for path in paths:
            if path and path.is_file():
                return path.resolve()
        return None

    g5_svg = first_existing(
        aircraft / "PA28" / "Models" / "Instruments" / "G5" / "G5.svg",
        aircraft / "Models" / "Instruments" / "G5" / "G5.svg",
        home / ".fgfs" / "Aircraft" / "PA28" / "Models" / "Instruments" / "G5" / "G5.svg",
    )
    g5_bezel = first_existing(
        aircraft / "PA28" / "Models" / "Instruments" / "G5" / "G5.png",
        aircraft / "Models" / "Instruments" / "G5" / "G5.png",
        home / ".fgfs" / "Aircraft" / "PA28" / "Models" / "Instruments" / "G5" / "G5.png",
    )
    gns_bezel = first_existing(
        aircraft / "PA28" / "Models" / "Instruments" / "GNS530" / "GNS530.png",
        aircraft / "Models" / "Instruments" / "GNS530" / "GNS530.png",
        home / ".fgfs" / "Aircraft" / "PA28" / "Models" / "Instruments" / "GNS530" / "GNS530.png",
    )
    fg1000 = fg / "Aircraft" / "Instruments-3d" / "FG1000"
    pages = fg1000 / "MFDPages"
    asset_paths = {
        "g5Svg": g5_svg,
        "g5Bezel": g5_bezel,
        "gns530Bezel": gns_bezel,
        "gma1347Bezel": fg1000 / "GMA1347" / "GMA1347.png",
        "g1000EisStrip": pages / "EIS.svg",
        "g1000Pfd": pages / "PFDInstruments.svg",
        "g1000PfdSurround": pages / "SurroundPFD.svg",
        "g1000MfdSurround": pages / "Surround.svg",
        "g1000MfdMap": pages / "NavigationMap.svg",
        "g1000MfdFlightPlan": pages / "ActiveFlightPlanNarrow.svg",
        "g1000MfdDirectTo": pages / "DirectTo.svg",
        "g1000MfdEis": pages / "EIS.svg",
        "g1000MfdNearest": pages / "NearestAirports.svg",
        "g1000MfdChecklist": pages / "Checklist.svg",
        "g1000MfdTraffic": pages / "TrafficMap.svg",
        "gma1347Xml": fg1000 / "GMA1347" / "GMA1347.xml",
        "gma1347Ac": fg1000 / "GMA1347" / "GMA1347.ac",
        "g1000PfdXml": fg1000 / "GDU104X" / "GDU-1040.1.xml",
        "g1000MfdXml": fg1000 / "GDU104X" / "GDU-1040.2.xml",
    }
    result = {key: _file_url(value) for key, value in asset_paths.items() if value and value.is_file()}
    result["g5Available"] = bool(g5_svg and g5_bezel)
    result["gns530Available"] = bool(gns_bezel)
    result["g1000Available"] = all(key in result for key in ("g1000Pfd", "g1000PfdSurround", "g1000MfdSurround", "g1000MfdMap"))
    result["gma1347Available"] = "gma1347Xml" in result and "gma1347Ac" in result and "gma1347Bezel" in result
    result["gma1347SourceKind"] = "AC3D model + original FlightGear texture"
    return result


def _svg_namespace(root):
    if root.tag.startswith("{"):
        return root.tag.split("}", 1)[0] + "}"
    return ""


def _element_map(root):
    return {node.attrib.get("id"): node for node in root.iter() if node.attrib.get("id")}


def build_gma1347_scene(ac3d_path: str | Path) -> dict | None:
    """Export and cache FlightGear's real GMA 1347 AC3D mesh as Qt Quick 3D."""
    ac_path = Path(ac3d_path).expanduser().resolve()
    if not ac_path.is_file():
        return None
    texture_path = ac_path.with_name("GMA1347.png")
    signature_hash = hashlib.sha256()
    signature_hash.update(b"panel-studio-gma1347-qtquick3d-r2-pickable")
    signature_hash.update(ac_path.read_bytes())
    if texture_path.is_file():
        signature_hash.update(texture_path.read_bytes())
    signature = signature_hash.hexdigest()[:24]

    cache_root = Path.home() / ".cache" / "panel-studio" / "garmin" / "gma1347" / signature
    scene_file = cache_root / "Gma1347.qml"
    manifest_file = cache_root / "scene-manifest.json"
    if scene_file.is_file() and manifest_file.is_file():
        try:
            manifest = json.loads(manifest_file.read_text(encoding="utf-8"))
            if manifest.get("signature") == signature:
                return {
                    "scene_path": scene_file,
                    "mesh_objects": int(manifest.get("mesh_objects", 0)),
                    "face_count": int(manifest.get("face_count", 0)),
                    "cache_hit": True,
                }
        except (OSError, ValueError, TypeError):
            pass

    cache_root.mkdir(parents=True, exist_ok=True)
    obj_path = cache_root / "gma1347.obj"
    try:
        from .ac3d import export_obj
        part = {
            "path": str(ac_path),
            "offset": (0.0, 0.0, 0.0),
            "rotation": (0.0, 0.0, 0.0),
            "root_filter": False,
            "id": "gma1347",
            "model_id": "gma1347",
            "label": "GMA1347",
        }
        stats = export_obj([part], obj_path, cockpit_only_root=False)
    except Exception:
        return None

    try:
        import PySide6
        balsam = Path(PySide6.__file__).resolve().parent / "balsam"
        if not balsam.is_file():
            return None
        env = os.environ.copy()
        env["QT_QPA_PLATFORM"] = "offscreen"
        env["QT_QUICK_BACKEND"] = "software"
        completed = subprocess.run(
            [
                str(balsam),
                "--outputPath", str(cache_root),
                "--removeRedundantMaterials",
                str(obj_path),
            ],
            capture_output=True,
            text=True,
            timeout=90,
            env=env,
            check=False,
        )
        if completed.returncode != 0 or not scene_file.is_file():
            return None
        # Preserve every AC3D sub-object as a pickable Quick 3D mesh. These
        # retain source object names such as softkey.COM1MIC / softkey.PA,
        # which map directly to the GMA1347.xml physical pick animations.
        scene_source = scene_file.read_text(encoding="utf-8")
        model_count = scene_source.count("Model {")
        if model_count:
            scene_source = scene_source.replace("Model {", "Model {" + chr(10) + "            pickable: true")
            scene_file.write_text(scene_source, encoding="utf-8")
        manifest = {
            "signature": signature,
            "source": str(ac_path),
            "mesh_objects": int(stats.get("object_count", 0)),
            "face_count": int(stats.get("face_count", 0)),
            "texture": str(texture_path) if texture_path.is_file() else "",
            "converter": "Qt Quick 3D Balsam",
        }
        manifest_file.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
        return {
            "scene_path": scene_file,
            "mesh_objects": manifest["mesh_objects"],
            "face_count": manifest["face_count"],
            "cache_hit": False,
        }
    except (OSError, subprocess.SubprocessError):
        return None


def _set_svg_text(node, value: str):
    if node is None:
        return
    spans = [child for child in node.iter() if child.tag.endswith("tspan")]
    if spans:
        spans[0].text = str(value)
        for span in spans[1:]:
            span.text = ""
    else:
        node.text = str(value)


def _append_transform(node, transform: str):
    if node is None:
        return
    current = node.attrib.get("transform", "").strip()
    node.set("transform", (current + " " + transform).strip())


def _apply_g5_canvas_clips(root):
    """Recreate the parent-frame clips installed by FlightGear's G5 Canvas script."""
    namespace = _svg_namespace(root)
    parent_map = {child: parent for parent in root.iter() for child in list(parent)}
    clip_ids = (
        "asi.tape_clip",
        "asi.rollingdigits_clip",
        "alt.rollingdigits_clip",
        "hdg.scale_clip",
        "ap.alt.pointer_clip",
        "bat.status_clip",
    )
    defs = next((node for node in list(root) if node.tag.endswith("defs")), None)
    if defs is None:
        defs = ET.Element(namespace + "defs")
        root.insert(0, defs)
    applied = 0
    for clip_id in clip_ids:
        clip = next((node for node in root.iter() if node.attrib.get("id") == clip_id), None)
        target_id = clip_id[:-5]
        target = next((node for node in root.iter() if node.attrib.get("id") == target_id), None)
        if clip is None or target is None:
            continue
        parent = parent_map.get(target)
        clip_parent = parent_map.get(clip)
        if parent is None:
            continue
        clip_path_id = "ps-" + clip_id.replace(".", "-")
        # QtSvg in the ROCK 5B image honours luminance masks but currently
        # ignores SVG clipPath on generated element groups. A white rect on a
        # transparent/black mask reproduces the G5 Canvas parent clip reliably.
        rect_attrs = {key: value for key, value in clip.attrib.items()
                      if key in {"x", "y", "width", "height", "rx", "ry", "transform"}}
        mask_attrs = {
            "id": clip_path_id,
            "maskUnits": "userSpaceOnUse",
            "maskContentUnits": "userSpaceOnUse",
            "mask-type": "luminance",
        }
        mask_attrs.update(rect_attrs)
        mask = ET.SubElement(defs, namespace + "mask", mask_attrs)
        ET.SubElement(mask, namespace + "rect", {
            **rect_attrs,
            "fill": "#ffffff",
            "stroke": "none",
        })
        wrapper = ET.Element(namespace + "g", {
            "id": "ps-clip-wrap-" + target_id.replace(".", "-"),
            "mask": f"url(#{clip_path_id})",
        })
        child_index = list(parent).index(target)
        parent.remove(target)
        wrapper.append(target)
        parent.insert(child_index, wrapper)
        if clip_parent is not None:
            clip_parent.remove(clip)
        applied += 1
    return applied


def render_g5_data_url(svg_path: str | Path, state: dict) -> str:
    """Render a state-updated copy of the original 320x240 PA-28 G5 SVG to a PNG data URL."""
    if not state.get("powered", True):
        return ""

    source = Path(svg_path)
    if not source.is_file():
        return ""

    values = dict(DEFAULT_G5_STATE)
    values.update(state or {})
    for key in ("pitch", "roll", "airspeed", "altitude", "heading", "groundspeed", "baro", "slip", "selectedAltitude"):
        try:
            values[key] = float(values[key])
        except (TypeError, ValueError):
            values[key] = float(DEFAULT_G5_STATE[key])

    values["pitch"] = max(-30.0, min(30.0, values["pitch"]))
    values["roll"] = max(-60.0, min(60.0, values["roll"]))
    values["airspeed"] = max(0.0, min(220.0, values["airspeed"]))
    values["altitude"] = max(-1000.0, min(25000.0, values["altitude"]))
    values["heading"] = values["heading"] % 360.0
    values["groundspeed"] = max(0.0, min(250.0, values["groundspeed"]))
    values["baro"] = max(26.0, min(33.0, values["baro"]))
    values["slip"] = max(-1.0, min(1.0, values["slip"]))

    try:
        root = ET.fromstring(source.read_bytes())
    except (OSError, ET.ParseError):
        return ""
    _apply_g5_canvas_clips(root)
    index = _element_map(root)

    heading = values["heading"]
    altitude = values["altitude"]
    airspeed = values["airspeed"]

    text_values = {
        "heading": f"{int(round(heading)) % 360:03d}°",
        "gs": f"{int(round(values['groundspeed'])):03d}",
        "qnh": f"{values['baro']:4.2f}",
        "asi.10": f"{int(airspeed // 10):02d}" if airspeed >= 30 else "--",
        "alt.1000": f"{int(altitude // 1000):02d}",
        "alt.100": f"{int((altitude % 1000) // 100):01d}",
        "ap.alt": f"{int(round(values['selectedAltitude'])):5d}",
        "ap.annun": "AP" if values["autopilot"] else "",
        "vert.annun": str(values["verticalMode"]),
        "lat.annun": str(values["lateralMode"]),
        "vert.number": "",
    }
    if str(values["verticalMode"]).upper() == "ALT":
        text_values["vert.number"] = f"{int(round(values['selectedAltitude'])):d}"
    elif str(values["verticalMode"]).upper() == "VS":
        text_values["vert.number"] = "500"

    # Element names follow the original G5.nas tape window order, not
    # a simple top-to-bottom numerical sequence.
    tape_windows = ((200, 2), (100, 1), (0, 0), (-100, 4), (-200, 3))
    for offset, window in tape_windows:
        key = "altBig" + str(window)
        text_values[key] = f"{int(math.floor((altitude + offset) / 1000)):02d}"
        small_key = "altSmall" + str(window)
        value = int(math.floor((altitude + offset) / 100))
        text_values[small_key] = f"{value % 1000:03d}"

    def heading_label(delta):
        value = int(math.floor(((heading + delta) % 360) / 10) * 10)
        return f"{value:03d}"

    text_values.update({
        "hdg0": heading_label(0),
        "hdg1": heading_label(10),
        "hdg2": heading_label(20),
        "hdg3": heading_label(-10),
    })
    for key, value in text_values.items():
        _set_svg_text(index.get(key), value)

    # The installed G5 Canvas script uses these same scale factors and elements.
    _append_transform(index.get("horizon"),
                      f"translate(0,{values['pitch'] * 7.2:.3f}) rotate({-values['roll']:.3f},160,360)")
    _append_transform(index.get("rollpointer"), f"rotate({-values['roll']:.3f},160,360)")
    _append_transform(index.get("ball"), f"translate({-values['slip'] * 58:.3f},0)")
    _append_transform(index.get("asi.tape"), f"translate(0,{airspeed * 4:.3f})")
    _append_transform(index.get("alt.tape"), f"translate(0,{(altitude % 100) * 0.6:.3f})")
    _append_transform(index.get("alt.rollingdigits"), f"translate(0,{(altitude % 100) * 0.9:.3f})")
    _append_transform(index.get("hdg.scale"), f"translate({-(heading % 10) * 5:.3f},0)")

    # Render the SVG with Qt's own SVG engine, preserving the original vector artwork.
    try:
        from PySide6.QtCore import QByteArray, QBuffer, QIODevice
        from PySide6.QtGui import QImage, QPainter
        from PySide6.QtSvg import QSvgRenderer

        svg_bytes = ET.tostring(root, encoding="utf-8", xml_declaration=True)
        renderer = QSvgRenderer(QByteArray(svg_bytes))
        if not renderer.isValid():
            return ""
        image = QImage(640, 480, QImage.Format_ARGB32_Premultiplied)
        image.fill(0)
        painter = QPainter(image)
        renderer.render(painter)
        painter.end()
        buffer = QBuffer()
        buffer.open(QIODevice.WriteOnly)
        image.save(buffer, "PNG")
        encoded = base64.b64encode(bytes(buffer.data())).decode("ascii")
        return "data:image/png;base64," + encoded
    except Exception:
        return ""




DEFAULT_GNS530_STATE = {
    "powered": True,
    "boot_phase": "NAV",
    "page": "NAV",
    "range_nm": 10,
    "range_index": 4,
    "cdi_source": "GPS",
    "com_active": "124.850",
    "com_standby": "121.500",
    "nav_active": "110.500",
    "nav_standby": "108.000",
    "waypoint": "KJAX",
    "direct_to_active": False,
    "message": "GPS NAV",
    "flight_plan": ["KSSI", "KJAX"],
    "cursor": 0,
    "cursor_digit": 0,
    "selected_field": "waypoint",
    "track_deg": 274,
    "desired_track_deg": 270,
    "bearing_deg": 182,
    "distance_nm": 24.6,
    "ete_min": 18,
    "cross_track_nm": 0.2,
    "obs_course": 270,
    "obs_mode": False,
    "gps_satellites": 8,
    "gps_status": "3D NAV",
    "messages": ["GPS NAV · KSSI TO KJAX", "DATABASE TRAINING MODE"],
    "procedures": ["RNAV RWY 13", "VOR RWY 13", "NO PROCEDURE SELECTED"],
}


def _format_com_frequency(value):
    try:
        return f"{max(118.0, min(136.975, float(value))):07.3f}"
    except (TypeError, ValueError):
        return "124.850"


def _format_nav_frequency(value):
    try:
        return f"{max(108.0, min(117.95, float(value))):06.2f}"
    except (TypeError, ValueError):
        return "110.50"


def render_gns530_data_url(state: dict) -> str:
    """Render a local 320×240 GNS 530-style display using FlightGear training state.

    The bezel is the installed PA-28 GNS 530 texture. This renderer produces
    only the screen contents; it does not connect to FlightGear, radios or GPS.
    """
    values = dict(DEFAULT_GNS530_STATE)
    values.update(state or {})
    try:
        from PySide6.QtCore import QByteArray, QBuffer, QIODevice, QPoint, QRect
        from PySide6.QtGui import QImage, QPainter, QPen, QBrush, QColor, QFont
    except Exception:
        return ""

    image = QImage(320, 240, QImage.Format_ARGB32_Premultiplied)
    image.fill(QColor("#020807"))
    painter = QPainter(image)
    painter.setRenderHint(QPainter.TextAntialiasing, True)
    painter.setRenderHint(QPainter.Antialiasing, True)

    green = QColor("#9bd7a6")
    bright = QColor("#e5f2df")
    cyan = QColor("#75d6db")
    magenta = QColor("#ed8ddd")
    yellow = QColor("#f4dc85")
    dim = QColor("#638e78")
    white = QColor("#dbe9dc")
    black = QColor("#020807")

    def font(size=9, bold=False):
        f = QFont("DejaVu Sans Mono")
        f.setPixelSize(size)
        f.setBold(bold)
        return f

    def txt(x, y, value, color=green, size=9, bold=False):
        painter.setPen(color)
        painter.setFont(font(size, bold))
        painter.drawText(int(x), int(y), str(value))

    def line(x1,y1,x2,y2,color=dim,width=1):
        painter.setPen(QPen(color,width))
        painter.drawLine(int(x1),int(y1),int(x2),int(y2))

    def rect(x,y,w,h,color=dim,fill=None,width=1):
        painter.setPen(QPen(color,width))
        painter.setBrush(QBrush(fill) if fill is not None else Qt.NoBrush)
        painter.drawRect(int(x),int(y),int(w),int(h))
        painter.setBrush(Qt.NoBrush)

    from PySide6.QtCore import Qt

    if not values.get("powered", True):
        painter.fillRect(0,0,320,240,black)
        txt(117,114,"GNS 530",dim,13,True)
        txt(119,135,"POWER OFF",dim,8)
    else:
        page = str(values.get("page","NAV")).upper()
        com_active = _format_com_frequency(values.get("com_active"))
        com_standby = _format_com_frequency(values.get("com_standby"))
        nav_active = _format_nav_frequency(values.get("nav_active"))
        nav_standby = _format_nav_frequency(values.get("nav_standby"))

        # Two-frequency status strip: active values are bright; standby is cyan.
        painter.fillRect(0,0,320,38,QColor("#07110f"))
        txt(5,12,"COM",dim,7,True)
        txt(33,12,com_active,bright,9,True)
        txt(114,12,com_standby,cyan,9)
        txt(205,12,"VLOC",dim,7,True)
        txt(246,12,nav_active,bright,8,True)
        txt(5,28,"GPS",dim,7,True)
        txt(33,28,str(values.get("gps_status","3D NAV")),green,8)
        txt(148,28,"SAT",dim,7)
        txt(173,28,str(int(values.get("gps_satellites",8))),bright,8)
        txt(205,28,"STBY",dim,7)
        txt(246,28,nav_standby,cyan,8)
        line(0,36,319,36,dim)

        # Page title and common header.
        header = {
            "NAV":"NAVIGATION MAP",
            "DIRECT TO":"DIRECT TO WAYPOINT",
            "FLIGHT PLAN":"ACTIVE FLIGHT PLAN",
            "MENU":"MAIN MENU",
            "OBS":"OBSERVATION MODE",
            "MSG":"MESSAGES",
            "VNAV":"VERTICAL NAVIGATION",
            "PROCEDURES":"PROCEDURE SELECT",
        }.get(page,page)
        txt(6,49,header,bright,9,True)
        txt(253,49,f"{float(values.get('range_nm',10)):g}NM",cyan,8)
        line(4,54,316,54,dim)

        if page == "NAV":
            # Navigation map panel with range rings, route vector and waypoint labels.
            painter.fillRect(5,57,211,126,QColor("#03100d"))
            painter.setPen(QPen(QColor("#163c33"),1))
            for x in range(20,216,25):
                painter.drawLine(x,58,x,182)
            for y in range(65,183,20):
                painter.drawLine(5,y,215,y)
            painter.setPen(QPen(QColor("#2d6d59"),1))
            painter.setBrush(Qt.NoBrush)
            painter.drawEllipse(67,91,85,85)
            painter.drawEllipse(88,112,43,43)
            # Training-only route geometry; intentionally not a live aeronautical chart.
            line(40,157,177,77,magenta,2)
            painter.setBrush(QBrush(yellow)); painter.setPen(QPen(yellow,1))
            painter.drawEllipse(34,151,9,9)
            painter.setBrush(QBrush(cyan)); painter.setPen(QPen(cyan,1))
            painter.drawEllipse(173,73,9,9)
            # Position symbol and track vector.
            painter.setPen(QPen(bright,2))
            painter.drawLine(89,132,100,123)
            painter.drawLine(100,123,98,132)
            painter.drawLine(100,123,91,126)
            txt(9,174,"KSSI",yellow,8,True)
            txt(156,69,"KJAX",cyan,8,True)
            txt(6,66,"N",dim,7)
            # Right-side navigation data.
            line(220,57,220,183,dim)
            labels=[
                ("TRK",f"{int(values.get('track_deg',274))%360:03d}°"),
                ("DTK",f"{int(values.get('desired_track_deg',270))%360:03d}°"),
                ("BRG",f"{int(values.get('bearing_deg',182))%360:03d}°"),
                ("DIS",f"{float(values.get('distance_nm',24.6)):.1f}NM"),
                ("ETE",f"{int(values.get('ete_min',18)):02d}MIN"),
                ("XTK",f"{float(values.get('cross_track_nm',0.2)):.1f}NM"),
            ]
            y=70
            for label,value in labels:
                txt(228,y,label,dim,7,True)
                txt(228,y+10,value,bright,9,True)
                y+=20
            line(5,188,315,188,dim)
            txt(7,201,"DTK",dim,7); txt(36,201,f"{int(values.get('desired_track_deg',270))%360:03d}°",bright,9)
            txt(99,201,"DIS",dim,7); txt(127,201,f"{float(values.get('distance_nm',24.6)):.1f}NM",bright,9)
            txt(222,201,"GPS",cyan,8,True)
        elif page == "DIRECT TO":
            waypoint=str(values.get("waypoint","KJAX")).upper()[:5]
            txt(8,76,"WAYPOINT IDENTIFIER",dim,8,True)
            rect(8,86,145,28,cyan,QColor("#0a201b"),1)
            txt(16,105,waypoint,bright,17,True)
            cursor=int(values.get("cursor_digit",0))%max(1,len(waypoint))
            painter.setPen(QPen(yellow,2))
            painter.drawLine(16+cursor*13,108,27+cursor*13,108)
            txt(168,99,"ENT",yellow,9,True)
            txt(8,132,"SELECT WAYPOINT THEN PRESS ENT",green,8)
            txt(8,152,f"BRG {int(values.get('bearing_deg',182))%360:03d}°",bright,10)
            txt(116,152,f"DIS {float(values.get('distance_nm',24.6)):.1f}NM",bright,10)
            line(8,170,312,170,dim)
            txt(8,186,"RECENT / TRAINING WAYPOINTS",dim,8,True)
            txt(8,203,"KSSI   KJAX   KCRG   KSGJ   KGNV",cyan,9)
            txt(8,225,"LOCAL TRAINING DATABASE",yellow,7)
        elif page == "FLIGHT PLAN":
            flight_plan=list(values.get("flight_plan",["KSSI","KJAX"]))
            cursor=int(values.get("cursor",0))
            txt(7,70,"ACTIVE FLIGHT PLAN",dim,8,True)
            for i, ident in enumerate(flight_plan[:7]):
                y=91+i*17
                if i==cursor:
                    painter.fillRect(6,y-12,306,15,QColor("#184a3d"))
                txt(12,y,str(i+1).zfill(2),dim,8)
                txt(42,y,str(ident),bright if i==cursor else green,10,i==cursor)
                if i<len(flight_plan)-1:
                    txt(145,y,"LEG",dim,7)
                    txt(180,y,f"{int(values.get('desired_track_deg',270))%360:03d}°",cyan,8)
                    txt(255,y,f"{float(values.get('distance_nm',24.6)):.1f}",bright,8)
            line(6,211,314,211,dim)
            txt(8,226,"ENT=SELECT  CLR=BACK  FPL=PAGE",yellow,7)
        elif page == "MENU":
            items=["NAVIGATION MAP","FLIGHT PLAN","DIRECT TO","PROCEDURES","VNAV","MESSAGES","AUX / SYSTEM"]
            cursor=int(values.get("menu_cursor",0))%len(items)
            for i,item in enumerate(items):
                y=78+i*20
                if i==cursor: painter.fillRect(8,y-13,300,17,QColor("#184a3d"))
                txt(15,y,item,bright if i==cursor else green,9,i==cursor)
            txt(10,225,"TURN LARGE KNOB TO SELECT · ENT",yellow,7)
        elif page == "OBS":
            txt(8,80,"OBS COURSE",dim,8,True)
            txt(12,116,f"{int(values.get('obs_course',270))%360:03d}°",bright,25,True)
            txt(12,143,"CDI SOURCE",dim,8)
            txt(110,143,str(values.get("cdi_source","GPS")),cyan,12,True)
            txt(8,178,"OBS MODE " + ("ON" if values.get("obs_mode",False) else "OFF"),yellow,10)
            txt(8,220,"USE OUTER / INNER KNOBS TO SET COURSE",dim,7)
        elif page == "MSG":
            txt(8,72,"ACTIVE MESSAGES",dim,8,True)
            msgs=list(values.get("messages",[]))
            if not msgs: msgs=["NO MESSAGES"]
            for i,msg in enumerate(msgs[:6]):
                txt(10,96+i*20,f"{i+1:02d}  {str(msg)[:34]}",bright if i==0 else green,8)
            txt(8,220,"MSG TO REVIEW · CLR TO RETURN",yellow,7)
        elif page == "VNAV":
            txt(8,78,"VERTICAL NAVIGATION PROFILE",dim,8,True)
            txt(9,110,"TARGET ALT",dim,8)
            txt(139,110,f"{int(values.get('vnav_altitude',4500)):,} FT",bright,12,True)
            txt(9,139,"AT WAYPOINT",dim,8)
            txt(139,139,str(values.get("waypoint","KJAX")),cyan,11,True)
            txt(9,169,"REQUIRED V/S",dim,8)
            txt(139,169,f"{int(values.get('vnav_vsr',500)):+d} FPM",bright,11,True)
            txt(8,220,"VNAV PROFILE · TRAINING DATA",yellow,7)
        elif page == "PROCEDURES":
            txt(8,71,"AVAILABLE PROCEDURES",dim,8,True)
            procedures=list(values.get("procedures",[]))
            cursor=int(values.get("procedure_cursor",0))
            for i,item in enumerate(procedures[:6]):
                y=96+i*22
                if i==cursor: painter.fillRect(7,y-13,305,17,QColor("#184a3d"))
                txt(12,y,str(item),bright if i==cursor else green,8,i==cursor)
            txt(8,220,"SELECT · ENT TO ACTIVATE",yellow,7)
        else:
            txt(8,85,page,bright,13,True)
            txt(8,110,str(values.get("message","GPS NAV")),green,9)

        # Status/footer strip.
        line(0,230,319,230,dim)
        txt(5,239,str(values.get("message","GPS NAV"))[:33],cyan,7)
    painter.end()
    try:
        from PySide6.QtCore import QBuffer,QIODevice
        buffer=QBuffer()
        buffer.open(QIODevice.WriteOnly)
        image.save(buffer,"PNG")
        return "data:image/png;base64," + base64.b64encode(bytes(buffer.data())).decode("ascii")
    except Exception:
        return ""





DEFAULT_G1000_PFD_STATE = {
    "pitch": 2.0, "roll": -4.0, "slip": 0.0,
    "airspeed": 78.0, "altitude": 3500.0, "vsi": 0.0,
    "baro": 29.92, "heading": 274.0, "headingBug": 274.0,
    "selectedAltitude": 4500.0, "tas": 83.0, "groundspeed": 74.0,
    "oat": 18.0, "course": 270.0, "cdiSource": "GPS",
    "xtrack": 0.18, "deviationDots": 0.4, "from": 0,
    "annunciation": "ENR", "dmeSource": "NAV1", "dmeFrequency": 110.50,
    "dmeDistance": 24.6, "brg1Source": "NAV1", "brg1Waypoint": "KSSI",
    "brg1Distance": 24.6, "brg1Bearing": 45.0,
    "brg2Source": "NAV2", "brg2Waypoint": "KJAX",
    "brg2Distance": 52.0, "brg2Bearing": 190.0,
}


def _apply_g1000_altitude_display(index, altitude: float, selected_altitude: float, put):
    """Apply FlightGear's altitude tape, roller and selected-altitude bug transforms."""
    if altitude < 0:
        put("Alt11100", f"- {int(math.ceil(abs(altitude)/100)):3d}")
    elif altitude < 100:
        put("Alt11100", "")
    else:
        put("Alt11100", f"{int(math.floor(altitude/100)):3d}")

    _append_transform(index.get("PFDInstrumentsAltLint00011"),
                      f"translate(0,{math.fmod(altitude,100)*1.24:.3f})")
    absolute_altitude = abs(altitude)
    if altitude < 0:
        _append_transform(index.get("PFDInstrumentsLintAlt"),
                          f"translate(0,{math.fmod(absolute_altitude,100)*-0.57375:.3f})")
        altitude_central = -(int(absolute_altitude/100)*100)
    else:
        _append_transform(index.get("PFDInstrumentsLintAlt"),
                          f"translate(0,{math.fmod(absolute_altitude,100)*0.57375:.3f})")
        altitude_central = int(absolute_altitude/100)*100

    put("AltBigC", "")
    put("AltSmallC", "")
    for place in range(1,7):
        altitude_up = altitude_central + place*100
        altitude_down = altitude_central - place*100

        def altitude_roller(number):
            offset = -30.078
            prefix = ""
            if number < 0:
                number = -number
                prefix = "-"
                offset += 15.039
            if number == 0:
                big, small = "", "0"
            elif number % 500 == 0:
                big, small = f"{prefix}{number}", ""
            elif number < 1000:
                big, small = "", f"{prefix}{int(number % 1000)}"
                offset = -30.078
            elif number < 10000 and number % 500:
                big, small = f"{prefix}{int(number/1000)}", f"{int(number % 1000)}"
                offset += 15.039
            else:
                big, small = f"{prefix}{int(number/1000)}", f"{int(number % 1000)}"
                offset += 30.078
            return big, small, offset

        big_up, small_up, offset_up = altitude_roller(altitude_up)
        big_down, small_down, offset_down = altitude_roller(altitude_down)
        put(f"AltBigU{place}", big_up)
        put(f"AltSmallU{place}", small_up)
        put(f"AltBigD{place}", big_down)
        put(f"AltSmallD{place}", small_down)
        _append_transform(index.get(f"PFDInstrumentsAltSmallU{place}"),
                          f"translate({offset_up:.3f},0)")
        _append_transform(index.get(f"PFDInstrumentsAltSmallD{place}"),
                          f"translate({offset_down:.3f},0)")

    # The original SVG has one altitude-trend marker; true trend data is not
    # yet bound, so keep it neutral instead of inventing a vertical-speed trend.
    _append_transform(index.get("PFDInstrumentsAltitude-Trend-Indicator"),
                      "scale(1,0.000) translate(0,284.5)")
    selected_delta = max(-300.0, min(300.0, altitude-selected_altitude))
    _append_transform(index.get("PFDInstrumentsSelectedALT-bug"),
                      f"translate(0,{selected_delta*0.567:.3f})")


def render_g1000_pfd_data_url(svg_path: str | Path, state: dict) -> str:
    """Update FlightGear's native G1000 PFD SVG using its installed Nasal scale factors."""
    source = Path(svg_path)
    if not source.is_file():
        return ""
    values = dict(DEFAULT_G1000_PFD_STATE)
    values.update(state or {})
    ranges = {
        "pitch": (-80, 80), "roll": (-180, 180), "slip": (-1, 1),
        "airspeed": (0, 300), "altitude": (-1000, 60000), "vsi": (-4500, 4500),
        "baro": (26, 33), "heading": (0, 359.9), "headingBug": (0, 359.9),
        "selectedAltitude": (-1000, 60000), "tas": (0, 400), "groundspeed": (0, 400),
        "oat": (-80, 80), "course": (0, 359.9),
    }
    for key, (low, high) in ranges.items():
        try:
            values[key] = max(low, min(high, float(values[key])))
        except (TypeError, ValueError):
            values[key] = DEFAULT_G1000_PFD_STATE[key]
    values["cdiSource"] = str(values.get("cdiSource", "GPS")).upper()
    if values["cdiSource"] not in {"GPS", "NAV1", "NAV2"}:
        values["cdiSource"] = "GPS"

    try:
        root = ET.fromstring(source.read_bytes())
    except (OSError, ET.ParseError):
        return ""
    index = _element_map(root)

    def put(key, value):
        _set_svg_text(index.get("PFDInstruments" + key), str(value))

    pitch, roll, slip = values["pitch"], values["roll"], values["slip"]
    ias, alt = values["airspeed"], values["altitude"]
    heading = values["heading"]

    # PFDInstruments.nas native FlightGear transforms, expressed in SVG space.
    _append_transform(index.get("PFDInstrumentsHorizon"),
                      f"translate(0,{pitch * 6.849:.3f}) rotate({-roll:.3f},459,282.8)")
    _append_transform(index.get("PFDInstrumentsbankPointer"), f"rotate({-roll:.3f})")
    _append_transform(index.get("PFDInstrumentsSlipSkid"), f"translate({-20 * slip:.3f},0)")
    _append_transform(index.get("PFDInstrumentsSpeedTape"), f"translate(0,{ias * 5.711:.3f})")
    # SpeedLint1 is a rolling digit column clipped by FlightGear Canvas to
    # the parent instrument window. Standalone Qt SVG has no Canvas parent
    # clip, so hide that column and retain the source's calibrated tape + IAS
    # digital window rather than drawing the unmasked digit strip across the PFD.
    speed_lint = index.get("PFDInstrumentsSpeedLint1")
    if speed_lint is not None:
        style = speed_lint.attrib.get("style", "")
        speed_lint.set("style", style + ";display:none")
    _append_transform(index.get("PFDInstrumentsVSI"), f"translate(0,{max(-4500,min(4500,values['vsi'])) * -0.03465:.3f})")
    _append_transform(index.get("PFDInstrumentsRose"), f"rotate({-heading:.3f})")
    _append_transform(index.get("PFDInstrumentsHeading-bug"), f"rotate({values['headingBug']:.3f})")

    put("Speed110", f"{int(ias//10):2d}" if ias >= 10 else "")
    put("VSIText", f"{int(round(values['vsi']/10)*10):d}")
    put("TAS-text", f"{int(round(values['tas']))}KT")
    put("GSPD-text", f"{int(round(values['groundspeed']))}KT")

    _apply_g1000_altitude_display(
        index,
        alt,
        values["selectedAltitude"],
        put,
    )

    put("BARO-text", f"{values['baro']:.2f}IN")
    oat = values["oat"]
    put("OAT-text", f"{oat:.1f} °C" if abs(oat)<10 else f"{oat:.0f} °C")
    put("HDG-text", f"{int(round(heading))%360:03d}°")
    put("SelectedHDG-text", f"{int(round(values['headingBug']))%360:03d}°")
    put("SelectedALT-text", f"{int(round(values['selectedAltitude'])):d}")
    put("SelectedCRS-text", f"{int(round(values['course']))%360:03d}°")

    # Match FlightGear's PFDInstruments.nas updateCDI/updateCDISource/
    # updateDME/updateBRG1/updateBRG2 rather than retaining SVG defaults.
    source = str(values.get("cdiSource", "GPS")).upper()
    put("CDI-SRC-text", source)
    put("CDI-GPS-ANN-text", str(values.get("annunciation", "ENR")))
    put("CDI-GPS-XTK-text", f"XTK {abs(float(values.get('xtrack', 0.0))):.2f}NM")
    put("DME1-SRC-text", str(values.get("dmeSource", "NAV1")))
    put("DME1-FREQ-text", f"{float(values.get('dmeFrequency', 110.50)):.2f}")
    put("DME1-DST-text", f"{float(values.get('dmeDistance', 24.6)):.1f}NM")
    for brg in (1, 2):
        put(f"BRG{brg}-SRC-text", str(values.get(f"brg{brg}Source", "OFF")))
        put(f"BRG{brg}-WPID-text", str(values.get(f"brg{brg}Waypoint", "NO DATA")))
        put(f"BRG{brg}-DST-text", f"{float(values.get(f'brg{brg}Distance', 0.0)):.1f}NM")

    def set_visible(node, visible):
        if node is None:
            return
        style = node.attrib.get("style", "")
        # SVG style declarations are last-wins; append an explicit display
        # declaration so the source artwork's default visibility is overridden.
        node.set("style", style + (";display:inline" if visible else ";display:none"))

    # The active source owns CDI, TO/FROM and pointer presentation.
    set_visible(index.get("PFDInstrumentsCDI-SRC-text"), True)
    for nav_source in ("GPS", "NAV1", "NAV2"):
        active = source == nav_source
        for suffix in ("-pointer", "-CDI", "-FROM", "-TO"):
            set_visible(index.get("PFDInstruments" + nav_source + suffix), active)
    set_visible(index.get("PFDInstrumentsGPS-CTI-diamond"), source == "GPS")
    set_visible(index.get("PFDInstrumentsCDI-GPS-ANN-text"), source == "GPS")
    set_visible(index.get("PFDInstrumentsCDI-GPS-XTK-text"),
                source == "GPS" and abs(float(values.get("deviationDots", 0.0))) > 2.0)
    # FlightGear: FROM==0 selects TO; FROM!=0 selects FROM.
    from_flag = bool(values.get("from", 0))
    set_visible(index.get("PFDInstruments" + source + "-TO"), not from_flag)
    set_visible(index.get("PFDInstruments" + source + "-FROM"), from_flag)
    _append_transform(index.get("PFDInstrumentsCDI"),
                      f"rotate({float(values['course'])-heading:.3f})")
    _append_transform(index.get("PFDInstrumentsGPS-CTI-diamond"),
                      f"rotate({float(values.get('deviationDots', 0.0))*12.0:.3f})")

    # DME and bearing pointers.
    set_visible(index.get("PFDInstrumentsDME1"), True)
    for brg in (1, 2):
        brg_source = str(values.get(f"brg{brg}Source", "OFF")).upper()
        enabled = brg_source != "OFF"
        set_visible(index.get(f"PFDInstrumentsBRG{brg}"), enabled)
        set_visible(index.get(f"PFDInstrumentsBRG{brg}-pointer"), enabled)
        if enabled:
            _append_transform(index.get(f"PFDInstrumentsBRG{brg}-pointer"),
                              f"rotate({float(values.get(f'brg{brg}Bearing', 0.0))-heading:.3f})")
    # No selected-airspeed bug is modeled yet; hide the installed SVG's
    # default placeholder (99999) rather than showing an impossible value.
    for element_id in ("PFDInstrumentsSelectedSPD-bg", "PFDInstrumentsSelectedSPD-text",
                       "PFDInstrumentsSelectedSPD-bug", "PFDInstrumentsSelectedSPD-symbol"):
        node = index.get(element_id)
        if node is not None:
            node.set("style", node.attrib.get("style", "") + ";display:none")

    # Select the actual GPS/NAV1/NAV2 course-deviation indicator used by the G1000.
    for key in ("GPS", "NAV1", "NAV2"):
        node = index.get("PFDInstruments" + key + "-CDI")
        if node is not None:
            style = node.attrib.get("style", "")
            if key == values["cdiSource"]:
                style = style.replace("display:none", "display:inline")
                style = style.replace("display: none", "display:inline")
            else:
                if "display:" in style:
                    style = style.replace("display:inline", "display:none")
                    style = style.replace("display: inline", "display:none")
                else:
                    style = style + ";display:none"
            node.set("style", style)

    try:
        from PySide6.QtCore import QByteArray, QBuffer, QIODevice
        from PySide6.QtGui import QImage, QPainter
        from PySide6.QtSvg import QSvgRenderer
        data = ET.tostring(root, encoding="utf-8", xml_declaration=True)
        renderer = QSvgRenderer(QByteArray(data))
        if not renderer.isValid():
            return ""
        image = QImage(1024, 768, QImage.Format_ARGB32_Premultiplied)
        image.fill(0)
        painter = QPainter(image)
        renderer.render(painter)
        painter.end()
        buffer = QBuffer()
        buffer.open(QIODevice.WriteOnly)
        image.save(buffer, "PNG")
        return "data:image/png;base64," + base64.b64encode(bytes(buffer.data())).decode("ascii")
    except Exception:
        return ""


def render_g1000_eis_strip_data_url(svg_path: str | Path) -> str:
    """Crop FlightGear's permanent EIS strip to its native narrow left column."""
    source = Path(svg_path)
    if not source.is_file():
        return ""
    try:
        from PySide6.QtCore import QByteArray, QBuffer, QIODevice
        from PySide6.QtGui import QImage, QPainter
        from PySide6.QtSvg import QSvgRenderer

        root = ET.parse(source).getroot()
        # EIS.svg is 744x1052, but its actual engine strip occupies the left
        # ~150px. Crop through viewBox so the SVG renderer retains local
        # <use href="#..."> references without a sourceRect overload.
        root.set("viewBox", "0 0 160 1052")
        root.set("width", "160")
        root.set("height", "1052")
        data = ET.tostring(root, encoding="utf-8", xml_declaration=True)
        renderer = QSvgRenderer(QByteArray(data))
        if not renderer.isValid():
            return ""
        image = QImage(160, 1052, QImage.Format_ARGB32_Premultiplied)
        image.fill(0)
        painter = QPainter(image)
        try:
            renderer.render(painter)
        finally:
            painter.end()
        buffer = QBuffer()
        if not buffer.open(QIODevice.WriteOnly):
            return ""
        try:
            if not image.save(buffer, "PNG"):
                return ""
            raw = bytes(buffer.data())
        finally:
            buffer.close()
        return "data:image/png;base64," + base64.b64encode(raw).decode("ascii")
    except Exception:
        return ""


__all__ = ["DEFAULT_G5_STATE", "DEFAULT_GNS530_STATE", "DEFAULT_G1000_PFD_STATE", "discover_garmin_trainer_assets", "render_g5_data_url", "render_gns530_data_url", "render_g1000_pfd_data_url", "render_g1000_eis_strip_data_url"]
