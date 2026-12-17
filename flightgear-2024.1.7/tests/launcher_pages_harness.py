#!/usr/bin/env python3
# Loads the MGA launcher pages (Demos, Controls with its Sound check, a Settings-style Sound section) from a
# patched FlightGear source tree in a mock launcher (PySide6, offscreen) and clicks through them.
# Not run in CI: it needs PySide6 and a FlightGear 2024.1.7 source tree with flightgear-mga-on-2024.1.7.patch
# and flightgear-launcher-demos-sound-test.patch applied. Run:
#   QT_QPA_PLATFORM=offscreen python3 -I launcher_pages_harness.py ~/builds/flightgear-2024.1.7/src/GUI/qml
import os, shutil, sys, tempfile
os.environ["QT_QPA_PLATFORM"] = "offscreen"
from PySide6.QtCore import QObject, Signal, Slot, Property, QUrl, QTimer, QMetaObject, Qt
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine, qmlRegisterSingletonType, qmlRegisterModule

src = sys.argv[1]
work = tempfile.mkdtemp()
qml = os.path.join(work, "qml"); shutil.copytree(src, qml)
with open(os.path.join(qml, "Harness.qml"), "w") as f:
    f.write('''import QtQuick 2.4
import QtQuick.Window 2.2
import FlightGear 1.0
Window {
    width: 900; height: 1400; visible: true
    property alias demosPage: demos
    property alias controlsPage: controls
    Column {
        anchors.fill: parent
        Demos { id: demos; objectName: "demosPage"; width: parent.width; height: 700 }
        Controls { id: controls; objectName: "controlsPage"; width: parent.width; height: 700 }
        Section { objectName: "soundSection"; title: "Sound"; width: parent.width; contents: [ SoundTest { } ] }
    }
}
''')

class Launcher(QObject):
    controlsToolFinished = Signal(str, bool, str)
    mgaDemoFinished = Signal(bool, str)
    soundTestFinished = Signal(bool, str)
    selectedAircraftChanged = Signal()
    searchChanged = Signal()
    def __init__(self):
        super().__init__(); self.calls = []
    def _get_search(self): return False
    isSearchActive = Property(bool, _get_search, notify=searchChanged)
    def _get_term(self): return ""
    settingsSearchTerm = Property(str, _get_term, notify=searchChanged)
    @Slot(str, "QVariantList", result=bool)
    def matchesSearch(self, term, kw): return False
    @Slot(result=str)
    def selectedAircraftId(self): return "PA28-161-160"
    @Slot(result="qint64")
    def controlsSavedStamp(self): return 0
    @Slot(str)
    def runControlsTool(self, what):
        self.calls.append(("controls", what))
        QTimer.singleShot(10, lambda: self.controlsToolFinished.emit(what, True, "ok"))
    @Slot(result=bool)
    def openControlsWindow(self): return True
    @Slot(str, str)
    def startMgaDemo(self, name, jet):
        self.calls.append(("demo", name, jet))
        ok = jet != "sr72"
        QTimer.singleShot(10, lambda: self.mgaDemoFinished.emit(ok, "Starting the demo. This window closes now." if ok
                                                               else "fgfs-mga: aircraft 'Cosmic-SR72' not found. Try: fgfs-mga list"))
    @Slot()
    def runSoundTest(self):
        self.calls.append(("sound",))
        QTimer.singleShot(10, lambda: self.soundTestFinished.emit(True, "Played the test chime (left, right, then both) on HDMI 1 Output."))

class Config(QObject):
    collect = Signal(); restore = Signal(); save = Signal()
    @Slot(str, str, "QVariant", result="QVariant")
    def getValueForKey(self, g, k, d): return d
    @Slot(str, str, "QVariant")
    def setValueForKey(self, g, k, v): pass

app = QGuiApplication([])
from enum import IntEnum
from PySide6.QtCore import QEnum
from PySide6.QtQuick import QQuickItem as _QI
from PySide6.QtQml import qmlRegisterType
class GettingStartedTip(_QI):   # stub of FG's C++ tip bubble (Section.qml shows one)
    @QEnum
    class Arrow(IntEnum):
        TopLeft = 0; TopCenter = 1; TopRight = 2; BottomLeft = 3; BottomCenter = 4; BottomRight = 5; LeftCenter = 6; RightCenter = 7; NoArrow = 8
    def __init__(self, parent=None):
        super().__init__(parent); self._t = ""; self._i = ""; self._a = 0
    tipChanged = Signal()
    def _gt(self): return self._t
    def _st(self, v): self._t = v
    text = Property(str, _gt, _st, notify=tipChanged)
    def _gi(self): return self._i
    def _si(self, v): self._i = v
    tipId = Property(str, _gi, _si, notify=tipChanged)
    def _ga(self): return self._a
    def _sa(self, v): self._a = v
    arrow = Property(int, _ga, _sa, notify=tipChanged)
qmlRegisterType(GettingStartedTip, "FlightGear", 1, 0, "GettingStartedTip")
qmlRegisterModule("FlightGear.Launcher", 1, 0)
qmlRegisterSingletonType(QUrl.fromLocalFile(os.path.join(qml, "Style.qml")), "FlightGear", 1, 0, "Style")
eng = QQmlApplicationEngine()
warnings = []
eng.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws if "image provider" not in w.toString()))  # FG's C++ icon provider is not mocked
L, C = Launcher(), Config()
eng.rootContext().setContextProperty("_launcher", L)
eng.rootContext().setContextProperty("_config", C)
eng.load(QUrl.fromLocalFile(os.path.join(qml, "Harness.qml")))
roots = eng.rootObjects()
fails = []
def check(cond, msg):
    print(("PASS  " if cond else "FAIL  ") + msg)
    if not cond: fails.append(msg)
check(bool(roots), "harness with Demos and Controls pages loads")
if not roots:
    print("\n".join(warnings)); sys.exit(1)
win = roots[0]
from PySide6.QtQuick import QQuickItem
demos = win.findChild(QQuickItem, "demosPage"); controls = win.findChild(QQuickItem, "controlsPage")

def find_buttons(item, text=None):
    out = []
    def walk(o):
        for c in o.childItems() if hasattr(o, "childItems") else []:
            if c.metaObject().className().startswith("Button") or c.property("text") is not None and c.metaObject().indexOfSignal("clicked()") >= 0:
                if text is None or c.property("text") == text: out.append(c)
            walk(c)
    walk(item); return out

def spin(ms=100):
    QTimer.singleShot(ms, app.quit); app.exec()

spin(200)
jets = [b.property("text") for b in find_buttons(demos) if b.metaObject().indexOfSignal("clicked()") >= 0]
check("F/A-XX" in jets and "YFQ-44A Fury" in jets and "SR-72" in jets, "Demos page shows the jet buttons (%d)" % len(jets))
fury = [b for b in find_buttons(demos, "YFQ-44A Fury")]
check(len(fury) == 2, "the Fury is offered for catapult and trap")
QMetaObject.invokeMethod(fury[0], "clicked", Qt.DirectConnection); spin(100)
check(("demo", "catapult", "fury") in L.calls, "clicking the Fury under catapult asks for fgfs-mga demo catapult fury")
check(demos.property("statusText").startswith("Starting the demo"), "status shows the demo is starting")
check(demos.property("busy") is True, "jet buttons lock while the demo starts")
# a failing check unlocks the page and shows fgfs-mga's reason
demos.setProperty("busy", False)
sr = find_buttons(demos, "SR-72")
QMetaObject.invokeMethod(sr[0], "clicked", Qt.DirectConnection); spin(100)
check(("demo", "walker", "sr72") in L.calls, "walker SR-72 asks for fgfs-mga demo walker sr72")
check("not found" in demos.property("statusText") and demos.property("busy") is False, "a failed check shows why and unlocks the buttons")
tb = find_buttons(controls, "Test sound")
check(len(tb) == 1, "Controls page has a Test sound button")
if tb:
    QMetaObject.invokeMethod(tb[0], "clicked", Qt.DirectConnection); spin(100)
    check(("sound",) in L.calls, "Test sound runs fgfs-mga sound-test")
sec = win.findChild(QQuickItem, "soundSection")
check(sec is not None and len(find_buttons(sec, "Test sound")) == 1, "Settings-style Sound section shows Test sound")
C.collect.emit(); C.save.emit(); C.restore.emit(); spin(50)
check(not warnings, "no QML warnings (%d)" % len(warnings))
for w in warnings[:15]: print("   ", w)
print("RESULT:", "FAILED" if fails else "ALL PASSED")
sys.exit(1 if fails else 0)
