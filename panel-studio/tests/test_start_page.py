"""--page lets Panel Trainer open on its own (fgfs-mga trainer)."""
import ast
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent


def load_start_pages():
    # main.py imports PySide6 at the top; read the pure parts without importing it
    src = (ROOT / "main.py").read_text(encoding="utf-8")
    tree = ast.parse(src)
    keep = [n for n in tree.body
            if (isinstance(n, ast.Assign) and any(getattr(t, "id", "") == "START_PAGES" for t in n.targets))
            or (isinstance(n, ast.FunctionDef) and n.name == "resolve_start_page")]
    ns = {}
    exec(compile(ast.Module(body=keep, type_ignores=[]), "main.py", "exec"), ns)
    return ns["START_PAGES"], ns["resolve_start_page"]


class StartPageTests(unittest.TestCase):
    def test_trainer_pages(self):
        pages, resolve = load_start_pages()
        self.assertEqual(resolve("trainer"), ("Panel Trainer", "lessons"))
        self.assertEqual(resolve("GARMIN"), ("Panel Trainer", "garmin"))
        self.assertEqual(resolve(""), ("Overview", "lessons"))
        with self.assertRaises(ValueError):
            resolve("nope")

    def test_every_page_exists_in_the_qml(self):
        pages, _ = load_start_pages()
        qml = (ROOT / "qml" / "Main.qml").read_text(encoding="utf-8")
        start = qml.index("function pageIndex(name)")
        block = qml[start:qml.index("}", qml.index("default:", start))]
        for title, mode in pages.values():
            if title != "Overview":
                self.assertIn(f'case "{title}"', block, title)
            self.assertIn(mode, ("lessons", "garmin"))
        self.assertIn('typeof startPage !== "undefined"', qml)
        self.assertIn('typeof startTrainerMode !== "undefined"', qml)


if __name__ == "__main__":
    unittest.main()
