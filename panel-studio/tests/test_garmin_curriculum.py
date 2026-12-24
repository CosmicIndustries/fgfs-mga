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
    assert len(courses) >= 10
    assert sum(len(course["lessons"]) for course in courses) >= 28
    assert {course["device"] for course in courses} == {
        "g5", "gns530", "g1000-pfd", "g1000-mfd", "gma1347", "g1000-nxi", "gtn", "lightbar"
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


def test_avionics_round2_trainers_have_their_own_units_and_courses():
    _app()
    bridge = AppBridge(str(Path.home() / ".fgfs" / "Aircraft"))
    # No installed artwork: the three are drawn from scratch and always open.
    bridge._garmin_trainer_assets = {}
    for device, course in (("g1000-nxi", "g1000-nxi-features"),
                           ("gtn", "gtn-nav-com-basics"),
                           ("lightbar", "lightbar-ab-swaths")):
        bridge.selectGarminTrainerDevice(device)
        assert bridge.garminTrainerDevice == device
        assert bridge.selectedGarminTrainerCourse["id"] == course
        assert bridge.garminTrainerLessonCount == 3
    assert bridge.nxiImageUrl.startswith("data:image/png;base64,")
    assert bridge.gtnImageUrl.startswith("data:image/png;base64,")
    assert bridge.lightbarImageUrl.startswith("data:image/png;base64,")

    bridge.selectGarminTrainerDevice("g1000-nxi")
    bridge.pressNxiSoftkey("MAP/HSI")
    bridge.pressNxiSoftkey("LAYOUT")
    bridge.pressNxiSoftkey("HSI MAP")
    assert bridge.nxiState["layout"] == "HSI"
    bridge.setNxiRoll(True, 1800.0)
    assert bridge.nxiState["callout"] == "2000 FT REMAINING"
    assert bridge.nxiState["station"] == "KEZM TWR"

    bridge.pressGtn("STBY-COM")
    for k in "121.175":
        bridge.pressGtn(k)
    bridge.pressGtn("ENTER")
    bridge.pressGtn("SWAP-COM")
    assert bridge.gtnState["com_active"] == "121.175"
    bridge.pressGtn("DIRECT")
    bridge.setGtnDirectEntry("kmcn")
    bridge.pressGtn("ACTIVATE")
    assert bridge.gtnState["direct_to"] == "KMCN" and bridge.gtnState["page"] == "MAP"

    bridge.lightbarAction("AB")
    bridge.lightbarAction("AB")
    bridge.setLightbarXtk(-8.0)
    assert bridge.lightbarState["xtk_text"].startswith("L")
    bridge.lightbarAction("NEXT")
    assert bridge.lightbarState["swath"] == 2
