"""Drives the Board window offscreen: builds the list, flies one check with a stand-in fgfs-mga,
answers "passed", marks another as a problem with a note, and copies the report.
Run with a Python that has PySide6 or PyQt5:  QT_QPA_PLATFORM=offscreen python3 test_board_window.py"""
import importlib.machinery, importlib.util, json, os, pathlib, sys, tempfile

REPO = pathlib.Path(__file__).resolve().parents[3]
tmp = tempfile.mkdtemp()
os.environ.update(HOME=tmp, FGFS_MGA_REPO=str(REPO), FGFS_MGA_SHARE=tmp + "/share",
                  FGFS_MGA_BOARD_TEST="object", QT_QPA_PLATFORM="offscreen")
stub = pathlib.Path(tmp, "fgfs-mga"); stub.write_text('#!/bin/sh\necho "stand-in fgfs-mga $*"\n'); stub.chmod(0o755)
os.environ["FGFS_MGA"] = str(stub)
loader = importlib.machinery.SourceFileLoader("board", str(REPO / "launcher/tools/fgfs-mga-board"))
spec = importlib.util.spec_from_loader("board", loader); board = importlib.util.module_from_spec(spec); loader.exec_module(board)

app, w, QtWidgets, QtCore = board.window()
checks = board.load_checks(str(REPO))
assert w.rows.count() == len(checks) + 1, w.rows.count()           # one card per check + stretch
assert "0 of %d done" % len(checks) in w.head.text()
QtWidgets.QMessageBox.question = staticmethod(lambda *a, **k: QtWidgets.QMessageBox.Yes)
w.fly(checks[0])
loop = QtCore.QEventLoop(); QtCore.QTimer.singleShot(5000, loop.quit)
w.proc.finished.connect(lambda *a: QtCore.QTimer.singleShot(50, loop.quit)); loop.exec() if hasattr(loop, "exec") else loop.exec_()
app.processEvents()
assert "stand-in fgfs-mga --lesson warrior-pattern" in w.log.toPlainText(), w.log.toPlainText()
st = json.load(open(tmp + "/share/board-checks-state.json"))
assert st["warrior-lesson"]["result"] == "pass", st
QtWidgets.QInputDialog.getText = staticmethod(lambda *a, **k: ("strip blank", True))
w.mark(checks[1], "problem")
assert "1 of" not in w.head.text() and "2 of %d done" % len(checks) in w.head.text(), w.head.text()
w.copy_report()
clip = QtWidgets.QApplication.clipboard().text()
assert "Warrior pattern lesson: pass" in clip and "problem (strip blank)" in clip, clip
# the Cabri check's helper starts beside the sim, through the board copy's own tool (not this window's code)
QtWidgets.QMessageBox.question = staticmethod(lambda *a, **k: QtWidgets.QMessageBox.Cancel)
w.log.clear()
w.fly([c for c in checks if c.get("watch")][0])
loop = QtCore.QEventLoop(); QtCore.QTimer.singleShot(8000, loop.quit)
w.proc.finished.connect(lambda *a: QtCore.QTimer.singleShot(50, loop.quit)); loop.exec() if hasattr(loop, "exec") else loop.exec_()
app.processEvents()
assert "hover_check.py 5502 1543 cw" in w.log.toPlainText() and "stand-in fgfs-mga cabri" in w.log.toPlainText(), w.log.toPlainText()
print("Board window: 7 checks passed")
