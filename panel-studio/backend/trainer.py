"""Visual flight-instrument lesson data sourced from installed FlightGear XML art."""
from __future__ import annotations

import os
import json
from pathlib import Path

from .fg_renderer import render_instrument_definition


def build_trainer_courses():
    """Load the authored course sequence metadata shipped with Panel Studio."""
    path = Path(__file__).resolve().parent.parent / "data" / "trainer_courses.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    return list(data.get("courses", []))


LESSONS = [
    {
        "key": "airspeed",
        "name_match": "C172-S Airspeed indicator",
        "title": "Airspeed indicator",
        "family": "Pitot-static · Air data",
        "question": "Which pressure source drives the airspeed indication?",
        "answer": "The airspeed indicator responds to the difference between pitot total pressure and static pressure.",
        "principle": "Pitot pressure rises with dynamic pressure; static pressure provides the reference. The instrument displays indicated airspeed, normally in knots.",
        "look_for": "Notice the airspeed scale and colored operating-range arcs. The green arc marks the normal operating range; the white arc is the flap operating range on the applicable aircraft.",
        "property_hint": "/velocities/airspeed-kt",
        "unit": "kt",
    },
    {
        "key": "attitude",
        "name_match": "C172-S Artifical horizon",
        "title": "Attitude indicator",
        "family": "Gyroscopic · Attitude",
        "question": "What does the miniature aircraft show relative to the horizon?",
        "answer": "It shows aircraft pitch and bank attitude relative to the artificial horizon.",
        "principle": "The display separates aircraft attitude from the outside horizon. Pitch is shown by the relative vertical position; bank is shown by the horizon tilt and bank scale.",
        "look_for": "Find the miniature aircraft, horizon line, pitch reference marks, and bank index. Move your eyes from the miniature aircraft to the horizon before interpreting the attitude.",
        "property_hint": "/orientation/pitch-deg · /orientation/roll-deg",
        "unit": "deg",
    },
    {
        "key": "altimeter",
        "name_match": "C172-S Altimeter",
        "title": "Altimeter",
        "family": "Pitot-static · Pressure altitude",
        "question": "Which pressure does the altimeter use, and what does the setting knob change?",
        "answer": "It senses static pressure. The barometric setting changes the reference used to display altitude.",
        "principle": "As static pressure decreases, the altimeter indicates a higher pressure altitude. The barometric subscale lets the pilot set the local pressure reference; it does not change the aircraft's true height.",
        "look_for": "Identify the long, middle, and short pointers and the barometric setting window. Read the scale deliberately; the pointers represent different orders of magnitude.",
        "property_hint": "/instrumentation/altimeter/indicated-altitude-ft · /instrumentation/altimeter/setting-inhg",
        "unit": "ft / inHg",
    },
    {
        "key": "heading",
        "name_match": "C172-S Heading gyro",
        "title": "Heading indicator",
        "family": "Gyroscopic · Direction",
        "question": "Why must a traditional heading indicator be checked against the magnetic compass?",
        "answer": "A conventional gyro heading indicator drifts because of gyro precession and other errors, so it needs periodic realignment.",
        "principle": "The gyro provides a stable directional reference over short intervals, but it is not a self-correcting magnetic compass. Cross-check and align it using the aircraft's approved procedure.",
        "look_for": "Locate the compass card, lubber line, and heading reference. Compare the indication to the magnetic compass under conditions suitable for a compass check.",
        "property_hint": "/instrumentation/heading-indicator/indicated-heading-deg",
        "unit": "deg",
    },
    {
        "key": "turn",
        "name_match": "C172-S Turn coordiantor",
        "title": "Turn coordinator",
        "family": "Gyroscopic · Rate and coordination",
        "question": "What does the inclinometer ball tell you during a turn?",
        "answer": "It indicates coordination: centered means coordinated; displaced means the turn is slipping or skidding.",
        "principle": "The miniature airplane indicates rate of turn (and, depending on design, roll response). The ball responds to apparent gravity and lateral acceleration. Step on the ball to correct coordination.",
        "look_for": "Separate the miniature airplane's rate-of-turn indication from the inclinometer ball. They communicate different information.",
        "property_hint": "/instrumentation/turn-indicator/indicated-turn-rate",
        "unit": "deg/s",
    },
    {
        "key": "vertical-speed",
        "name_match": "C172-S Vertical Velocity Indicator",
        "title": "Vertical speed indicator",
        "family": "Pitot-static · Vertical trend",
        "question": "What does a VSI measure, and why does its indication lag?",
        "answer": "It indicates the rate of climb or descent by sensing the rate of change of static pressure; its calibrated restriction creates lag.",
        "principle": "The diaphragm responds to changing static pressure while the case pressure changes through a calibrated leak. The pressure difference indicates vertical speed, usually in feet per minute.",
        "look_for": "Find the zero reference and climb/descent graduations. The VSI is a trend instrument; interpret it with altitude and attitude rather than chasing transient needle motion.",
        "property_hint": "/instrumentation/vertical-speed-indicator/indicated-speed",
        "unit": "ft/min",
    },
]


def build_trainer_instruments(aircraft_root: str | None = None, fg_root: str | None = None):
    fg = Path(fg_root or os.environ.get("FG_ROOT", "")).expanduser()
    if not fg.is_dir():
        candidates = [Path("/usr/share/games/flightgear"), Path("/usr/share/flightgear")]
        fg = next((p for p in candidates if p.is_dir()), fg)
    aircraft = Path(aircraft_root).expanduser() if aircraft_root else fg
    instrument_dir = fg / "Aircraft" / "Instruments"
    records = []
    for lesson in LESSONS:
        matches = sorted(instrument_dir.glob("*.xml"))
        definition = None
        for path in matches:
            try:
                import xml.etree.ElementTree as ET
                root = ET.parse(path).getroot()
                name_node = next((n for n in list(root) if n.tag.rsplit("}", 1)[-1].lower() == "name"), None)
                name = (name_node.text or "").strip() if name_node is not None else path.stem
            except (OSError, ET.ParseError):
                continue
            if name == lesson["name_match"]:
                definition = path
                break
        if definition is None:
            # Aircraft-specific or distribution-specific alternatives: keep exact
            # category only when an installed file's name is an exact match.
            continue
        try:
            rendered = render_instrument_definition(
                str(definition), str(aircraft), preview_size=256
            )
            records.append({
                **lesson,
                "definition": str(definition),
                "previewUrl": rendered["preview_url"],
                "width": rendered["width"],
                "height": rendered["height"],
                "layerCount": rendered["layer_count"],
                "renderStatus": rendered["render_status"],
                "warnings": rendered["warnings"],
            })
        except Exception as exc:
            records.append({
                **lesson, "definition": str(definition), "previewUrl": "",
                "width": 0, "height": 0, "layerCount": 0,
                "renderStatus": f"Preview failed: {exc}", "warnings": [str(exc)],
            })
    return records



def build_oem_trainer_courses():
    """Load validated, source-linked OEM avionics familiarization courses."""
    path = Path(__file__).resolve().parent.parent / "data" / "oem_avionics_courses.json"
    payload = json.loads(path.read_text(encoding="utf-8"))
    if payload.get("schema_version") != "1.0":
        raise ValueError("Unsupported OEM avionics trainer course schema")
    courses = payload.get("courses")
    if not isinstance(courses, list) or not courses:
        raise ValueError("OEM avionics trainer course list is empty or invalid")
    course_ids = set()
    for course in courses:
        course_id = course.get("id")
        if not course_id or course_id in course_ids:
            raise ValueError(f"Missing or duplicate OEM trainer course id: {course_id!r}")
        course_ids.add(course_id)
        lessons = course.get("lessons")
        if not isinstance(lessons, list) or not lessons:
            raise ValueError(f"{course_id}: at least one lesson is required")
        lesson_ids = set()
        for lesson in lessons:
            lesson_id = lesson.get("id")
            if not lesson_id or lesson_id in lesson_ids:
                raise ValueError(f"{course_id}: missing or duplicate lesson id: {lesson_id!r}")
            lesson_ids.add(lesson_id)
            for field in ("title", "objective", "briefing", "inspect", "active_recall", "answer", "verify"):
                if not str(lesson.get(field, "")).strip():
                    raise ValueError(f"{course_id}/{lesson_id}: missing {field}")
        if not course.get("source_urls"):
            raise ValueError(f"{course_id}: at least one primary source URL is required")
        if not course.get("scope_warning"):
            raise ValueError(f"{course_id}: scope warning is required")
    return courses
