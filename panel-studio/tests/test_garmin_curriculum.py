import json
from pathlib import Path

from PySide6.QtGui import QGuiApplication

from backend.bridge import AppBridge


def _app():
    return QGuiApplication.instance() or QGuiApplication([])


def test_garmin_curriculum_manifest_has_device_specific_procedures():
    root = Path(__file__).resolve().parents[1]
    data = json.loads((root / "data" / "garmin_courses.json").read_text())
    courses = data["courses"]
    assert len(courses) >= 7
    assert sum(len(course["lessons"]) for course in courses) >= 19
    assert {course["device"] for course in courses} == {
        "g5", "gns530", "g1000-pfd", "g1000-mfd", "gma1347"
    }
    for course in courses:
        assert course["title"]
        assert course["objective"]
        assert course["lessons"]
        for lesson in course["lessons"]:
            assert lesson["steps"]
            assert lesson["expected"]
            assert lesson["check"]
            assert lesson["answer"]


def test_garmin_course_selection_and_lesson_navigation_filter_by_device():
    _app()
    bridge = AppBridge(str(Path.home() / ".fgfs" / "Aircraft"))
    bridge._garmin_trainer_assets = {
        "g5Available": True,
        "gns530Available": True,
        "g1000Available": True,
        "gma1347Available": True,
    }

    # Device defaults to G5 and exposes only G5-specific courses.
    assert bridge.garminTrainerDevice == "g5"
    assert bridge.garminTrainerCourses
    assert all(course["device"] == "g5" for course in bridge.garminTrainerCourses)

    bridge.selectGarminTrainerCourse("g5-abnormal-and-limitations")
    assert bridge.selectedGarminTrainerCourse["id"] == "g5-abnormal-and-limitations"
    assert bridge.garminTrainerLessonCount == 2

    bridge.selectGarminTrainerLesson(1)
    assert bridge.garminTrainerLessonIndex == 1
    assert bridge.selectedGarminTrainerLesson["id"] == "g5-sensor-crosscheck"

    bridge.stepGarminTrainerLesson(-1)
    assert bridge.garminTrainerLessonIndex == 0
    bridge.stepGarminTrainerLesson(1)
    assert bridge.garminTrainerLessonIndex == 1

    bridge.selectGarminTrainerDevice("gns530")
    assert bridge.garminTrainerDevice == "gns530"
    assert all(course["device"] == "gns530" for course in bridge.garminTrainerCourses)
    assert bridge.selectedGarminTrainerCourse["device"] == "gns530"
    assert bridge.garminTrainerLessonIndex == 0

    bridge.selectGarminTrainerCourse("gns530-direct-to-flight-plan")
    assert bridge.selectedGarminTrainerCourse["id"] == "gns530-direct-to-flight-plan"
    assert bridge.selectedGarminTrainerLesson["id"] == "gns530-direct-to"

    bridge.selectGarminTrainerDevice("g1000-pfd")
    assert all(course["device"] == "g1000-pfd" for course in bridge.garminTrainerCourses)
    assert bridge.selectedGarminTrainerCourse["id"] == "g1000-pfd-scan"

    bridge.selectGarminTrainerDevice("g1000-mfd")
    assert bridge.selectedGarminTrainerCourse["id"] == "g1000-mfd-nav"

    bridge.selectGarminTrainerDevice("gma1347")
    assert bridge.selectedGarminTrainerCourse["id"] == "gma1347-audio-panel"
