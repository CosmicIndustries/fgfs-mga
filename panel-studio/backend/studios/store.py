"""Shared paths and small JSON storage for the studios (no Qt here).

Config, read by fgfs-mga at launch:   ~/.config/fgfs-mga/studio/   (XDG_CONFIG_HOME)
Cache, network answers kept offline: ~/.cache/fgfs-mga/studio/     (XDG_CACHE_HOME)
The winds aloft bulletins share fgfs-mga's own cache (~/.cache/fgfs-mga/windtemp-*.txt), so the studio and the
launcher read and fill the same files.
"""
from __future__ import annotations

import json
import os
import re
import tempfile
import time
from pathlib import Path

NAME_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,31}$")


def config_dir() -> Path:
    base = os.environ.get("XDG_CONFIG_HOME") or str(Path.home() / ".config")
    return Path(base) / "fgfs-mga" / "studio"


def launcher_cache_dir() -> Path:
    base = os.environ.get("XDG_CACHE_HOME") or str(Path.home() / ".cache")
    return Path(base) / "fgfs-mga"


def cache_dir() -> Path:
    return launcher_cache_dir() / "studio"


def repo_root() -> Path | None:
    """The fgfs-mga checkout this Panel Studio sits in (panel-studio/ is one of its folders), if it is one."""
    here = Path(__file__).resolve()
    for parent in here.parents:
        if (parent / "launcher" / "src" / "fgfs-mga").is_file():
            return parent
    env = os.environ.get("FGFS_MGA_REPO")
    if env and (Path(env) / "launcher" / "src" / "fgfs-mga").is_file():
        return Path(env)
    return None


def atomic_write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix="." + path.name + "-", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)


def read_json(path: Path, default=None):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return default


def write_json(path: Path, data) -> None:
    atomic_write(path, json.dumps(data, indent=2, sort_keys=True) + "\n")


def cache_put(key: str, text: str) -> None:
    """Keep a network answer for offline use."""
    atomic_write(cache_dir() / key, text)


def cache_get(key: str):
    """(text, age_seconds) or (None, None)."""
    p = cache_dir() / key
    try:
        return p.read_text(encoding="utf-8", errors="replace"), max(0.0, time.time() - p.stat().st_mtime)
    except OSError:
        return None, None


def age_text(age) -> str:
    if age is None:
        return "never fetched"
    age = int(age)
    if age < 90:
        return "just now"
    if age < 5400:
        return f"{age // 60} min ago"
    if age < 172800:
        return f"{age // 3600} h ago"
    return f"{age // 86400} days ago"
