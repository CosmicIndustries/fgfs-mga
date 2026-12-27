"""Read-only world inventory and explicit wrappers for existing scenery tools.

This module deliberately does not download, install, or modify scenery at import time.
Long-running operations are invoked only by an explicit World Studio action.
"""
from __future__ import annotations

import json
import os
import platform
import shutil
import subprocess
from pathlib import Path


ACTIONS = {
    "dds-stage": ("fgfs-mga-photo-dds", "make", 1800),
    "dds-enable": ("fgfs-mga-photo-dds", "on", 300),
    "dds-disable": ("fgfs-mga-photo-dds", "off", 300),
    "photo-snow": ("fgfs-mga-photo-snow", None, 1800),
    "season-fix": ("fgfs-mga-photo-season-fix", None, 120),
    "season-undo": ("fgfs-mga-photo-season-fix", "--undo", 120),
}

COMMUNITY_REFERENCES = {
    "osm2city": "https://osm2city.readthedocs.io/en/latest/",
    "photoscenery": "https://wiki.flightgear.org/Photoscenery",
    "util-paisagem": "https://github.com/leandroarndt/util-paisagem",
    "scenery-database": "https://scenery.flightgear.org/",
    "ai-aircraft-sounds": "https://wiki.flightgear.org/Sounds_for_AI_aircraft",
    "custom-scenery": "https://wiki.flightgear.org/Portal:Scenery",
}


def _repo_root() -> Path | None:
    here = Path(__file__).resolve()
    for parent in here.parents:
        if (parent / "launcher" / "src" / "fgfs-mga").is_file():
            return parent
    env = os.environ.get("FGFS_MGA_REPO")
    if env:
        candidate = Path(env).expanduser()
        if (candidate / "launcher" / "src" / "fgfs-mga").is_file():
            return candidate.resolve()
    return None


def _fg_home() -> Path:
    return Path(os.environ.get("FG_HOME") or (Path.home() / ".fgfs")).expanduser()


def _orthophotos() -> Path:
    return Path(os.environ.get("ORTHO_DIR") or (_fg_home() / "Scenery-Addons" / "Orthophotos")).expanduser()


def _installed_addons() -> Path:
    return _fg_home() / "FlightGear-2024.1-Addons-MGA"


def _tool_path(name: str, root: Path | None) -> Path | None:
    candidates = []
    if root:
        candidates.append(root / "launcher" / "tools" / name)
    candidates.append(Path.home() / ".local" / "share" / "fgfs-mga" / "tools" / name)
    for candidate in candidates:
        if candidate.is_file() and os.access(candidate, os.X_OK):
            return candidate
    found = shutil.which(name)
    return Path(found) if found else None


def _elf_machine(path: str, depth: int = 0) -> int | None:
    """Read the ELF machine of a binary or its shebang interpreter without executing it."""
    if depth > 2:
        return None
    try:
        with open(path, "rb") as stream:
            header = stream.read(64)
    except OSError:
        return None
    if header.startswith(bytes((127,)) + b"ELF") and len(header) >= 20:
        byte_order = "little" if header[5] == 1 else "big" if header[5] == 2 else None
        return int.from_bytes(header[18:20], byte_order) if byte_order else None
    if not header.startswith(b"#!"):
        return None
    try:
        words = header.splitlines()[0][2:].decode("utf-8", "replace").strip().split()
    except (IndexError, UnicodeError):
        return None
    if not words:
        return None
    interpreter = words[0]
    if Path(interpreter).name == "env":
        args = [w for w in words[1:] if not w.startswith("-")]
        if not args or not Path(args[0]).name.startswith("python"):
            return None
        interpreter = shutil.which(args[0])
    else:
        if not Path(interpreter).name.startswith("python"):
            return None
        if not os.path.isabs(interpreter):
            interpreter = shutil.which(interpreter)
    return _elf_machine(interpreter, depth + 1) if interpreter else None


def _python_interpreter(path: str) -> str | None:
    """Return a simple Python shebang interpreter; compiled AppImages return None."""
    try:
        with open(path, "rb") as stream:
            header = stream.readline(512)
    except OSError:
        return None
    if not header.startswith(b"#!"):
        return None
    words = header[2:].decode("utf-8", "replace").strip().split()
    if not words:
        return None
    interpreter = words[0]
    if Path(interpreter).name == "env":
        args = [word for word in words[1:] if not word.startswith("-")]
        if not args or not Path(args[0]).name.startswith("python"):
            return None
        return shutil.which(args[0])
    if not Path(interpreter).name.startswith("python"):
        return None
    return interpreter if os.path.isabs(interpreter) else shutil.which(interpreter)


def _python_version_at_least(interpreter: str, required: tuple[int, int]) -> bool:
    """Query only the interpreter's version string; never import or run the target application."""
    try:
        result = subprocess.run(
            [interpreter, "--version"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, text=True, errors="replace", timeout=5, check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return False
    import re
    match = re.search(r"Python\s+(\d+)\.(\d+)", result.stdout or "")
    return bool(result.returncode == 0 and match and (int(match.group(1)), int(match.group(2))) >= required)


def _photoscenery_compatible(path: str, machine: str) -> bool:
    if not _native_executable(path, machine):
        return False
    interpreter = _python_interpreter(path)
    # The upstream standalone AppImage is self-contained; its source/entry-point installation
    # requires Python >=3.15 as documented by the upstream project.
    return interpreter is None or _python_version_at_least(interpreter, (3, 15))


def _native_executable(path: str, machine: str) -> bool:
    expected = 183 if machine in ("aarch64", "arm64") else 62 if machine in ("x86_64", "amd64") else None
    return expected is not None and _elf_machine(path) == expected


def _tile_inventory(path: Path) -> dict:
    counts = {"png": 0, "dds": 0}
    total_bytes = 0
    if not path.is_dir():
        return {"exists": False, "png": 0, "dds": 0, "bytes": 0}
    for directory, dirs, files in os.walk(path, followlinks=False):
        dirs[:] = [d for d in dirs if not (Path(directory) / d).is_symlink()]
        for filename in files:
            f = Path(directory) / filename
            try:
                if f.is_symlink() or not f.is_file():
                    continue
                ext = f.suffix.lower().lstrip(".")
                if ext in counts:
                    counts[ext] += 1
                    total_bytes += f.stat().st_size
            except OSError:
                continue
    return {"exists": True, **counts, "bytes": total_bytes}


def inspect_world() -> dict:
    """Return local status only; never makes a network request or changes files."""
    root = _repo_root()
    fg_home = _fg_home()
    ortho = _orthophotos()
    machine = platform.machine().lower()
    tools = {}
    for action, (name, _arg, _timeout) in ACTIONS.items():
        p = _tool_path(name, root)
        tools[action] = str(p) if p else ""

    world_paths = []
    if root:
        for rel in (
            "world/scenery/world_visibility.py",
            "world/scenery/world_tile_streaming.py",
            "world/scenery/forest_lod.py",
            "world/scenery/osm_forest_adapter.py",
            "launcher/addons/mga-wildlife/README.md",
            "launcher/addons/mga-ambient/README.md",
            "launcher/addons/mga-ambient/tools/build_sounds.py",
            "world/scenery/elevation_fusion.py",
        ):
            if (root / rel).is_file():
                world_paths.append(rel)

    audio_catalog = {}
    if root:
        catalog_path = root / "world" / "audio" / "world-acoustic-catalog.json"
        try:
            audio_catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            audio_catalog = {}
    audio_summary = {
        "domains": len(audio_catalog.get("domains", [])),
        "candidate_total": (audio_catalog.get("candidate_register", {}) or {}).get("total", 0),
        "candidate_bed": (audio_catalog.get("candidate_register", {}) or {}).get("bed", 0),
        "candidate_chorus": (audio_catalog.get("candidate_register", {}) or {}).get("chorus", 0),
        "candidate_event": (audio_catalog.get("candidate_register", {}) or {}).get("event", 0),
        "layers": (audio_catalog.get("current_ambient", {}) or {}).get("layers", 0),
        "unique_ids": (audio_catalog.get("current_ambient", {}) or {}).get("unique_freesound_ids", 0),
        "rights_status": (audio_catalog.get("candidate_register", {}) or {}).get("rights_status", ""),
        "priorities": audio_catalog.get("acquisition_priorities", []),
    }

    addons = _installed_addons()
    wildlife_source = bool(root and (root / "launcher" / "addons" / "mga-wildlife").is_dir())
    ambient_source = bool(root and (root / "launcher" / "addons" / "mga-ambient").is_dir())
    wildlife_installed = (addons / "mga-wildlife").is_dir()
    ambient_installed = (addons / "mga-ambient").is_dir()

    util_path = shutil.which("util-paisagem") or shutil.which("utilpaisagem")
    util_native = bool(util_path and _native_executable(util_path, machine))
    util_python = _python_interpreter(util_path) if util_path else None
    util_python_ok = (util_python is None or _python_version_at_least(util_python, (3, 15)))
    util_launchable = bool(util_native and util_python_ok)
    util_status = "installed" if util_path else "not detected"
    util_note = "No executable found on PATH."
    if machine in ("aarch64", "arm64"):
        util_note = (
            "The upstream v0.8.1 release publishes an x86_64 AppImage, not an ARM64 binary. "
            "Do not install that AppImage on this board. A native build or a separate x86_64 host is required."
        )
    if util_path and not util_native:
        util_note = "A command was found, but its executable/interpreter architecture is not verified for this machine; launch is disabled."
    elif util_path and not util_python_ok:
        util_note = "A native Python entry point was found, but this source install requires Python 3.15 or newer; launch is disabled."
    elif util_path and util_launchable and machine in ("aarch64", "arm64"):
        util_note = "Found a native ARM64 executable with a compatible runtime; launch is available as an explicit user action."
    elif util_path and util_launchable:
        util_note = "Found a native executable with a compatible runtime; launch is available as an explicit user action."
    elif not util_path and machine in ("x86_64", "amd64"):
        util_note = "No executable found. The upstream project publishes an x86_64 AppImage."

    return {
        "repo": str(root) if root else "",
        "fg_home": str(fg_home),
        "orthophotos": str(ortho),
        "tiles": _tile_inventory(ortho),
        "machine": machine,
        "tools": tools,
        "world_components": world_paths,
        "audio_catalog": audio_summary,
        "osm2city": {
            "status": "native FlightGear/TerraSync integration",
            "commands": ["fgfs-mga --osm all", "fgfs-mga --osm buildings,roads", "fgfs-mga --osm-download"],
            "note": "Use the existing FlightGear OSM2City layer selection; do not install a parallel OSM renderer."
        },
        "wildlife": {
            "status": "present" if wildlife_source or wildlife_installed else "not detected",
            "location": str(addons / "mga-wildlife") if wildlife_installed else "",
            "note": "The existing wildlife add-on owns population, habitat and actor behaviour."
        },
        "ambient": {
            "status": "present" if ambient_source or ambient_installed else "not detected",
            "location": str(addons / "mga-ambient") if ambient_installed else "",
            "note": "The current audio add-on owns beds, songs, events and its licence-gated cutter."
        },
        "photoscenery_generator": {
            "status": util_status,
            "path": util_path or "",
            "launchable": util_launchable,
            "note": util_note,
            "upstream": COMMUNITY_REFERENCES["util-paisagem"]
        },
        "references": COMMUNITY_REFERENCES,
    }


def run_tool(action: str, fg_root: str = "") -> dict:
    """Run one allowlisted, local scenery utility after an explicit user click."""
    if action not in ACTIONS:
        raise ValueError("unknown World Studio action")
    root = _repo_root()
    tool_name, arg, timeout = ACTIONS[action]
    tool = _tool_path(tool_name, root)
    if not tool:
        raise FileNotFoundError(f"{tool_name} is not installed")
    argv = [str(tool)] + ([arg] if arg else [])
    env = os.environ.copy()
    env["ORTHO_DIR"] = str(_orthophotos())
    if action == "photo-snow":
        argv.extend(["--photos", str(_orthophotos())])
    if action in ("season-fix", "season-undo") and fg_root:
        argv.append(str(Path(fg_root).expanduser()))
    if root:
        env.setdefault("FGFS_MGA_REPO", str(root))
    result = subprocess.run(
        argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        text=True, errors="replace", timeout=timeout, env=env, check=False,
    )
    return {
        "ok": result.returncode == 0,
        "action": action,
        "exit_code": result.returncode,
        "output": (result.stdout or "")[-12000:],
    }


def launch_photoscenery_generator(offline: bool = False) -> dict:
    """Launch a separately installed photoscenery generator; never installs one."""
    if offline:
        return {"ok": False, "message": "Offline mode is on; external photoscenery fetching is disabled."}
    command = shutil.which("util-paisagem") or shutil.which("utilpaisagem")
    if not command:
        return {"ok": False, "message": "Útil Paisagem is not installed as a native executable on PATH."}
    machine = platform.machine().lower()
    if not _photoscenery_compatible(command, machine):
        return {"ok": False, "message": "The photoscenery executable's architecture could not be verified as native; refusing to launch it."}
    # AppImages are not looked up here; a native PATH executable is still checked by the OS at launch.
    try:
        subprocess.Popen(
            [command], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            start_new_session=True, close_fds=True,
        )
    except OSError as exc:
        return {"ok": False, "message": f"Could not launch photoscenery generator: {exc}"}
    return {
        "ok": True,
        "message": f"Started {command}. Export into { _orthophotos() } to use the existing MGA photo pipeline.",
        "machine": machine,
    }
