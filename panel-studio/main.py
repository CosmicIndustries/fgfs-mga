import argparse
import os
import sys
from pathlib import Path

from PySide6.QtGui import QGuiApplication, QFont
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtCore import QUrl

from backend.bridge import AppBridge


def default_fg_root() -> str:
    candidates = [
        os.environ.get("FG_ROOT"),
        str(Path.home() / ".fgfs" / "fgdata_2024_1"),
        str(Path.home() / "builds" / "fg-2024.1.7" / "prefix-aeonwave" / "lib" / "FlightGear"),
        "/usr/share/games/flightgear",
        "/usr/share/flightgear",
    ]
    for candidate in candidates:
        if candidate and Path(candidate).is_dir() and (Path(candidate) / "Aircraft").is_dir():
            return str(Path(candidate).expanduser().resolve())
    return ""


def default_aircraft_root() -> str:
    candidates = [
        os.environ.get("FLIGHTGEAR_AIRCRAFT_ROOT"),
        str(Path.home() / ".fgfs" / "Aircraft"),
        "/usr/share/games/flightgear/Aircraft",
        "/usr/share/flightgear/Aircraft",
    ]
    for candidate in candidates:
        if candidate and Path(candidate).is_dir():
            return str(Path(candidate).expanduser().resolve())
    return str(Path.home() / ".fgfs" / "Aircraft")


# Pages Panel Studio can open on (--page). "trainer" and "garmin" open Panel Trainer directly,
# so it can be launched on its own (fgfs-mga trainer) without going through the Overview.
START_PAGES = {
    "overview": ("Overview", "lessons"),
    "library": ("Aircraft Library", "lessons"),
    "cockpit": ("Cockpit Studio", "lessons"),
    "catalog": ("Instrument Catalog", "lessons"),
    "trainer": ("Panel Trainer", "lessons"),
    "garmin": ("Panel Trainer", "garmin"),
    "systems": ("Systems Graph", "lessons"),
    "live": ("Live Preview", "lessons"),
    "livery": ("Livery Studio", "lessons"),
}


def resolve_start_page(name: str) -> tuple[str, str]:
    """Return (page title, trainer mode) for a --page value; unknown names raise ValueError."""
    key = (name or "overview").strip().lower()
    if key not in START_PAGES:
        raise ValueError(f"unknown page {name!r}; choose one of: {', '.join(START_PAGES)}")
    return START_PAGES[key]


def main() -> int:
    parser = argparse.ArgumentParser(description="Panel Studio")
    parser.add_argument("--aircraft-root", default=default_aircraft_root(),
                        help="Directory containing FlightGear aircraft folders")
    parser.add_argument("--fg-root", default=default_fg_root(),
                        help="FlightGear data root (sets FG_ROOT for asset resolution)")
    parser.add_argument("--page", default="overview", choices=sorted(START_PAGES),
                        help="Page to open on: trainer (Panel Trainer courses) or garmin (Garmin "
                             "avionics trainer) open Panel Trainer on its own")
    args = parser.parse_args()
    start_page, start_trainer_mode = resolve_start_page(args.page)
    if args.fg_root:
        os.environ["FG_ROOT"] = str(Path(args.fg_root).expanduser().resolve())

    # The desktop session exports QT_QUICK_BACKEND=software, which forces
    # every QML frame onto the CPU and disables Qt Quick 3D. Panel Studio uses
    # the ROCK 5B Mali-G610 via Qt's OpenGL RHI backend.
    os.environ.pop("QT_QUICK_BACKEND", None)
    os.environ["QSG_RHI_BACKEND"] = "opengl"
    app = QGuiApplication(sys.argv)
    app.setApplicationName("Panel Studio 0.5.24")
    app.setOrganizationName("Cosmic Industries")
    app.setFont(QFont("Inter", 10))

    bridge = AppBridge(args.aircraft_root)
    engine = QQmlApplicationEngine()
    root_context = engine.rootContext()
    root_context.setContextProperty("appBridge", bridge)
    root_context.setContextProperty("startPage", start_page)
    root_context.setContextProperty("startTrainerMode", start_trainer_mode)
    qml_file = Path(__file__).resolve().parent / "qml" / "Main.qml"
    engine.load(QUrl.fromLocalFile(str(qml_file)))

    if not engine.rootObjects():
        return 2
    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())
