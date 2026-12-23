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
bd = board.load_board(str(REPO))
def hidden(): return sum(1 for c in checks if board.standing(str(REPO), board.load_state(), c, bd.get("confirmed"))[0] == "passed")
h0 = hidden()
assert w.rows.count() == len(checks) - h0 + 1, (w.rows.count(), h0)    # a card per check still to fly + stretch
assert (not h0) or ("%d passed and hidden" % h0) in w.head.text(), w.head.text()
w.show_all.setChecked(True); assert w.rows.count() == len(checks) + 1, w.rows.count()   # "Show passed checks too"
w.show_all.setChecked(False); assert w.rows.count() == len(checks) - h0 + 1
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
assert w.rows.count() == len(checks) - hidden() + 1 and board.standing(str(REPO), board.load_state(), checks[1], bd.get("confirmed"))[0] == "problem"
w.copy_report()
clip = QtWidgets.QApplication.clipboard().text()
assert "Still passed, nothing they cover changed" in clip and "Warrior pattern lesson" in clip and "problem (strip blank)" in clip, clip
# the Cabri check's helper starts beside the sim, through the board copy's own tool (not this window's code)
QtWidgets.QMessageBox.question = staticmethod(lambda *a, **k: QtWidgets.QMessageBox.Cancel)
w.log.clear()
w.fly([c for c in checks if c.get("watch")][0])
loop = QtCore.QEventLoop(); QtCore.QTimer.singleShot(8000, loop.quit)
w.proc.finished.connect(lambda *a: QtCore.QTimer.singleShot(50, loop.quit)); loop.exec() if hasattr(loop, "exec") else loop.exec_()
app.processEvents()
assert "hover_check.py 5502 1543 cw" in w.log.toPlainText() and "stand-in fgfs-mga cabri" in w.log.toPlainText(), w.log.toPlainText()
print("Board window: 9 checks passed")
