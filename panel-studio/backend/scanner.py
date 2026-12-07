"""Read-only FlightGear aircraft discovery and source-file inventory."""
from pathlib import Path
import os

RELEVANT_EXTENSIONS = {
    ".xml", ".nas", ".svg", ".png", ".jpg", ".jpeg", ".webp", ".gif",
    ".ac", ".obj", ".stg", ".json", ".txt", ".js", ".css", ".cfg", ".dds",
    ".rgb", ".rgba", ".sgi", ".bw", ".a", ".bmp", ".tga", ".tif", ".tiff", ".gif",
}
COCKPIT_HINTS = (
    "panel", "cockpit", "instrument", "hud", "gauge", "display", "mfd", "pfd",
    "annunciator", "knob", "switch", "radar", "efis",
)
SKIP_DIRS = {".git", "__pycache__", ".svn", "node_modules"}


def discover_roots(configured_root: str) -> list[str]:
    roots = []
    candidates = [
        configured_root,
        str(Path.home() / ".fgfs" / "Aircraft"),
        "/usr/share/games/flightgear/Aircraft",
        "/usr/share/flightgear/Aircraft",
    ]
    for candidate in candidates:
        if not candidate:
            continue
        path = Path(candidate).expanduser()
        if path.is_dir():
            resolved = str(path.resolve())
            if resolved not in roots:
                roots.append(resolved)
    return roots


def scan_aircraft(root: str, max_files_per_aircraft: int = 5000) -> list[dict]:
    base = Path(root).expanduser()
    if not base.is_dir():
        return []

    try:
        aircraft_dirs = sorted(
            (path for path in base.iterdir() if path.is_dir() and not path.name.startswith(".")),
            key=lambda path: path.name.lower()
        )
    except (PermissionError, OSError):
        return []

    results = []
    for aircraft_dir in aircraft_dirs:
        file_count = 0
        inventory = []
        cockpit_files = []
        truncated = False

        for current, dirs, names in os.walk(aircraft_dir, followlinks=False):
            dirs[:] = sorted(
                [d for d in dirs if d not in SKIP_DIRS and not d.startswith(".")],
                key=str.lower
            )
            for name in sorted(names, key=str.lower):
                try:
                    path = Path(current) / name
                    if path.is_symlink() or not path.is_file():
                        continue
                    file_count += 1
                    suffix = path.suffix.lower()
                    if suffix not in RELEVANT_EXTENSIONS:
                        continue
                    relative = str(path.relative_to(aircraft_dir))
                    low = relative.lower()
                    is_cockpit = any(hint in low for hint in COCKPIT_HINTS)
                    entry = {
                        "path": relative,
                        "type": suffix or "file",
                        "size": path.stat().st_size,
                        "cockpit": is_cockpit,
                    }
                    if len(inventory) < max_files_per_aircraft:
                        inventory.append(entry)
                        if is_cockpit:
                            cockpit_files.append(entry)
                    else:
                        truncated = True
                except (PermissionError, OSError, ValueError):
                    continue

        results.append({
            "id": f"{aircraft_dir.resolve()}",
            "name": aircraft_dir.name.replace("_", " "),
            "folderName": aircraft_dir.name,
            "path": str(aircraft_dir.resolve()),
            "root": str(base.resolve()),
            "fileCount": file_count,
            "indexedCount": len(inventory),
            "cockpitCount": len(cockpit_files),
            "files": inventory,
            "cockpitFiles": cockpit_files,
            "truncated": truncated,
        })
    return results
