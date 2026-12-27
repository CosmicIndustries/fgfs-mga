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


# The studios in the one MGA Studio window (--studio). "panel" is Panel Studio itself, with its pages (--page).
STUDIO_TABS = ("panel", "weather", "model", "hangar", "demo", "sound", "world")


def resolve_studio_tab(name: str | None) -> str:
    """'' or None: the tab the window had open last; else one of STUDIO_TABS (ValueError otherwise)."""
    if not name:
        return ""
    key = name.strip().lower().rstrip("s") if name.strip().lower() not in STUDIO_TABS else name.strip().lower()
    if key not in STUDIO_TABS:
        raise ValueError(f"unknown studio {name!r}; choose one of: {', '.join(STUDIO_TABS)}")
    return key


def main() -> int:
    parser = argparse.ArgumentParser(description="MGA Studio: Panel Studio with the Weather, Model, Hangar, Demo "
                                                 "Weather, Model, Hangar, Demo, Sound and World studios as tabs")
    parser.add_argument("--aircraft-root", default=default_aircraft_root(),
                        help="Directory containing FlightGear aircraft folders")
    parser.add_argument("--fg-root", default=default_fg_root(),
                        help="FlightGear data root (sets FG_ROOT for asset resolution)")
    parser.add_argument("--page", default="overview", choices=sorted(START_PAGES),
                        help="Page to open on: trainer (Panel Trainer courses) or garmin (Garmin "
                             "avionics trainer) open Panel Trainer on its own")
    parser.add_argument("--studio", default="", choices=[""] + list(STUDIO_TABS) + ["demos"],
                        help="Studio tab to open on (default: the one open last time; --page opens on panel)")
    args = parser.parse_args()
    start_page, start_trainer_mode = resolve_start_page(args.page)
    studio_tab = resolve_studio_tab(args.studio) or ("panel" if "--page" in " ".join(sys.argv) else "")
    if args.fg_root:
        os.environ["FG_ROOT"] = str(Path(args.fg_root).expanduser().resolve())

    # The desktop session exports QT_QUICK_BACKEND=software, which forces
    # every QML frame onto the CPU and disables Qt Quick 3D. Panel Studio uses
    # the ROCK 5B Mali-G610 via Qt's OpenGL RHI backend.
    os.environ.pop("QT_QUICK_BACKEND", None)
    os.environ["QSG_RHI_BACKEND"] = "opengl"
    # Qt WebEngine (PySide6 Addons) shows MGA Sound Studio's own page inside the Sound tab; it must be set up
    # before the application. Without it the tab opens Sound Studio in its own window instead.
    web_engine = False
    try:
        from PySide6.QtWebEngineQuick import QtWebEngineQuick
        QtWebEngineQuick.initialize()
        web_engine = True
    except Exception:
        web_engine = False
    app = QGuiApplication(sys.argv)
    app.setApplicationName("MGA Studio 0.7.0")
    app.setOrganizationName("Cosmic Industries")
    app.setFont(QFont("Inter", 10))

    bridge = AppBridge(args.aircraft_root)
    from backend.studios.bridges import (StudioBridge, WeatherBridge, ModelBridge, HangarBridge, DemoBridge,
                                         SoundBridge, WorldBridge)
    studio = StudioBridge(studio_tab, os.environ.get("FG_ROOT", ""), args.aircraft_root)
    weather = WeatherBridge(studio)
    model = ModelBridge(studio)
    hangar = HangarBridge(studio)
    demos = DemoBridge(studio)
    sound = SoundBridge(studio, web_engine)
    world = WorldBridge(studio)
    app.aboutToQuit.connect(sound.stop)
    engine = QQmlApplicationEngine()
    root_context = engine.rootContext()
    root_context.setContextProperty("appBridge", bridge)
    for name, obj in (("studioBridge", studio), ("weatherBridge", weather), ("modelBridge", model),
                      ("hangarBridge", hangar), ("demoBridge", demos), ("soundBridge", sound), ("worldBridge", world)):
        root_context.setContextProperty(name, obj)
    root_context.setContextProperty("startPage", start_page)
    root_context.setContextProperty("startTrainerMode", start_trainer_mode)
    qml_file = Path(__file__).resolve().parent / "qml" / "Main.qml"
    engine.load(QUrl.fromLocalFile(str(qml_file)))

    if not engine.rootObjects():
        return 2
    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())
