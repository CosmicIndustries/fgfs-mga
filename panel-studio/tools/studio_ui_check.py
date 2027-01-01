#!/usr/bin/env python3
"""Open MGA Studio offscreen, go through every tab, drive each studio once and save a picture of each.

  QT_QPA_PLATFORM=offscreen python tools/studio_ui_check.py OUT_DIR [--aircraft-root DIR] [--fg-root DIR]
      [--set-file X-set.xml]

Fails (exit 1) on any QML warning or error from the window, on a tab that does not load, or on a studio
that does not show its result. Uses the real bridges, offline (nothing is fetched): the Weather tab shows
whatever is saved, the builder builds a preset, Model runs the ground test on --set-file, Hangar compares the
first two fleet types, Demo previews a demo, Sound shows whether MGA Sound Studio is installed and World inventories local scenery.
"""
import argparse
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from PySide6.QtCore import QTimer, QUrl, qInstallMessageHandler, QtMsgType  # noqa: E402
from PySide6.QtGui import QGuiApplication  # noqa: E402
from PySide6.QtQml import QQmlApplicationEngine  # noqa: E402
from PySide6.QtQuick import QQuickWindow  # noqa: E402,F401  (so the root object comes back as a QQuickWindow)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--aircraft-root", default=str(Path.home() / ".fgfs" / "Aircraft"))
    ap.add_argument("--fg-root", default=os.environ.get("FG_ROOT", ""))
    ap.add_argument("--set-file", default="")
    ap.add_argument("--taf-fixtures", action="store_true",
                    help="show the saved real TAFs in tests/fixtures (Ramstein's, and the military TAFs near KEZM) "
                         "in the Weather tab, for a look without the network")
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    if a.fg_root:
        os.environ["FG_ROOT"] = a.fg_root
    problems = []

    def handler(kind, ctx, msg):
        text = str(msg)
        if kind in (QtMsgType.QtWarningMsg, QtMsgType.QtCriticalMsg, QtMsgType.QtFatalMsg) and (
                ".qml" in text or "ReferenceError" in text or "TypeError" in text or "MGA Studio" in text):
            problems.append(text)
        print("[qt] " + text, file=sys.stderr)
    qInstallMessageHandler(handler)

    web = False
    try:
        from PySide6.QtWebEngineQuick import QtWebEngineQuick
        QtWebEngineQuick.initialize()
        web = True
    except Exception:
        pass
    app = QGuiApplication(sys.argv)
    from backend.bridge import AppBridge
    from backend.studios.bridges import StudioBridge, WeatherBridge, ModelBridge, HangarBridge, DemoBridge, SoundBridge, WorldBridge
    bridge = AppBridge(a.aircraft_root)
    studio = StudioBridge("panel", a.fg_root, a.aircraft_root)
    studio.setOffline(True)
    br = {"appBridge": bridge, "studioBridge": studio, "weatherBridge": WeatherBridge(studio), "modelBridge": ModelBridge(studio),
          "hangarBridge": HangarBridge(studio), "demoBridge": DemoBridge(studio), "soundBridge": SoundBridge(studio, web), "worldBridge": WorldBridge(studio)}
    eng = QQmlApplicationEngine()
    ctx = eng.rootContext()
    for k, v in br.items():
        ctx.setContextProperty(k, v)
    ctx.setContextProperty("startPage", "Overview")
    ctx.setContextProperty("startTrainerMode", "lessons")
    eng.load(QUrl.fromLocalFile(str(ROOT / "qml" / "Main.qml")))
    if not eng.rootObjects():
        print("Main.qml did not load", file=sys.stderr)
        return 1
    win = eng.rootObjects()[0]
    win.setProperty("width", 1440)
    win.setProperty("height", 900)
    steps = []
    results = {}

    def shot(name):
        img = win.grabWindow()
        p = out / ("studio-%s.png" % name)
        img.save(str(p))
        results[name] = str(p)

    def find(name):
        """By objectName through the visual tree: items a Repeater makes have no QObject parent, so findChild
        does not reach them."""
        stack = [win.contentItem()]
        while stack:
            it = stack.pop()
            if it.objectName() == name:
                return it
            stack.extend(it.childItems())
        return None

    def call(obj_name, method, *args):
        from PySide6.QtCore import QMetaObject, Q_ARG
        o = find(obj_name)
        if o is None:
            raise RuntimeError("no %s in the window" % obj_name)
        QMetaObject.invokeMethod(o, method, *[Q_ARG("QVariant", a) for a in args])

    def tab(t):
        def go():
            studio.setTab(t)
        return go

    def mod_tab(name, index, object_name, shot_name):
        def select():
            win.setProperty("activePage", "Mod Integrations")
            win.setProperty("modScreen", name)

        def verify():
            stack = find("modIntegrationScreens")
            screen = find(object_name)
            if stack is None:
                problems.append("Mod Integrations stack did not load")
            elif int(stack.property("currentIndex")) != index:
                problems.append("Mod Integrations %s selected index %r, expected %d" %
                                (name, stack.property("currentIndex"), index))
            if screen is None:
                problems.append("Mod Integrations screen %s did not load" % name)
            else:
                shot(shot_name)
        return select, verify

    def text_of(obj_name):
        o = find(obj_name)
        return o.property("text") if o is not None else None

    def feed_tafs():
        import json as _json
        from datetime import datetime as _dt, timezone as _tz
        from backend.studios import taf as _taf, weather as _wx
        fx = Path(__file__).resolve().parent.parent / "tests" / "fixtures"
        rows = _json.loads((fx / "taf-json-2027-01-01.json").read_text())
        etar = next(r for r in rows if r["icaoId"] == "ETAR")["rawTAF"]
        wb = br["weatherBridge"]
        wb._busy += 2
        wb._done("taf", {"lines": _wx.taf_lines(etar, "ETAR"), "raw": etar, "source": "tests/fixtures", "age": 0.0,
                         "live": True})
        wb._done("near", _wx.fetch_tafs_near(32.2142, -82.9958, 150.0, fetch=lambda u: (200, _json.dumps(rows)),
                                             now=_dt(2027, 1, 1, 3, 35, tzinfo=_tz.utc)))

    def check_tafs():
        if "Written against" not in (text_of("tafProblems") or "") and find("tafProblems") is None:
            problems.append("TAF problems line missing")
        if find("militaryTafs") is None:
            problems.append("military TAF card missing")

    steps += [lambda: shot("panel"), tab("weather"),
              lambda: call("weatherStudio", "fillFromPreset", br["weatherBridge"].presets[1]), lambda: None,
              lambda: shot("weather")]
    if a.taf_fixtures:
        def scroll(y):
            return lambda: find("weatherFlick").setProperty("contentY", y)
        steps += [feed_tafs, lambda: None, lambda: None, check_tafs, lambda: shot("weather-tafs"),
                  scroll(720), lambda: None, lambda: shot("weather-tafs-near"), scroll(1500), lambda: None,
                  lambda: shot("weather-plan"), scroll(0)]
    if a.set_file:
        steps += [tab("model"), lambda: br["modelBridge"].runTest(a.set_file, "0 4 8 12 16", "", "")] + [lambda: None] * 6 + \
                 [lambda: shot("model")]
    else:
        steps += [tab("model"), lambda: None, lambda: shot("model")]
    steps += [tab("hangar"), lambda: None, lambda: shot("hangar"), tab("demo"), lambda: None, lambda: shot("demo"),
              tab("sound"), lambda: None, lambda: shot("sound"), tab("world"), lambda: None, lambda: shot("world"), tab("panel"), lambda: shot("panel-again")]

    for mod_name, mod_index, object_name, image_name in (
        ("Engine", 0, "modScreenEngine", "mod-engine"),
        ("FDLAS", 1, "modScreenFdlas", "mod-fdlas"),
        ("Weather Radar", 2, "modScreenRadar", "mod-radar"),
        ("Red Griffin ATC", 3, "modScreenRedGriffin", "mod-red-griffin"),
    ):
        select, verify = mod_tab(mod_name, mod_index, object_name, image_name)
        steps += [select, verify]

    def prepare_oem_layout():
        win.setProperty("activePage", "Cockpit Studio")
        bridge.selectDisplayStyle("g5000h-uh60-style")
        bridge.addSelectedDisplayStyleToCanvas()
        if bridge.componentCount != 4:
            raise RuntimeError("G5000H profile did not create four editable PSIR display placeholders")

    def verify_oem_layout():
        if find("oemDisplayProfileRibbon") is None or find("oemDisplayProfileSelector") is None:
            raise RuntimeError("Panel Studio OEM display profile selector did not load")
        shot("oem-display-profile")

    def prepare_oem_trainer():
        if not bridge.selectOemTrainerCourseForDisplayStyle("g5000h-uh60-style"):
            raise RuntimeError("G5000H familiarization course was not linked to its display profile")
        win.setProperty("trainerMode", "oem")
        win.setProperty("activePage", "Panel Trainer")

    def verify_oem_trainer():
        if find("oemTrainerWorkspace") is None or find("oemTrainerLessonList") is None:
            raise RuntimeError("OEM Systems Lab did not load")
        if bridge.oemTrainerLessonCount != 3:
            raise RuntimeError("G5000H trainer course did not load its three lessons")
        shot("oem-trainer")

    steps += [prepare_oem_layout, verify_oem_layout, prepare_oem_trainer, verify_oem_trainer,
              lambda: win.setProperty("activePage", "Mod Integrations")]

    def check():
        for t in ("weather", "model", "hangar", "demo", "sound", "world"):
            ld = find("studio_" + t)
            if ld is None or ld.property("item") is None:          # a Loader that loaded has its item
                problems.append("tab %s did not load" % t)
        built = text_of("builtMetar") or ""
        if not built.startswith("METAR "):
            problems.append("Weather builder shows %r" % built)
        if a.set_file and not (text_of("modelStatus") or "").startswith(("tail strike", "nothing but")):
            problems.append("Model test shows %r" % text_of("modelStatus"))
        prev = text_of("demoPreview") or ""
        if not prev.startswith(("fgfs-mga ", "(not valid yet")):
            problems.append("Demo preview shows %r" % prev)
        print("builder:", built)
        print("model:", text_of("modelStatus"))
        print("demo preview:", prev)
        if win.property("activePage") != "Mod Integrations":
            problems.append("Mod Integrations workspace is not the final active page")
        print("sound:", text_of("soundText"))
        print("mod screens:", ", ".join(name for name in ("mod-engine", "mod-fdlas", "mod-radar", "mod-red-griffin") if name in results))
        print("OEM profile/trainer:", ", ".join(name for name in ("oem-display-profile", "oem-trainer") if name in results))
        print("pictures:", ", ".join(sorted(results.values())))
        app.exit(1 if problems else 0)

    def run(i=0):
        if i < len(steps):
            try:
                steps[i]()
            except Exception as e:
                problems.append("step %d: %s: %s" % (i, e.__class__.__name__, e))
                app.exit(1)
                return
            QTimer.singleShot(700, lambda: run(i + 1))
        else:
            try:
                check()
            except Exception as e:
                problems.append("check: %s: %s" % (e.__class__.__name__, e))
                app.exit(1)
    QTimer.singleShot(800, run)
    rc = app.exec()
    for p in problems:
        print("PROBLEM: " + p, file=sys.stderr)
    return rc


if __name__ == "__main__":
    sys.exit(main())
