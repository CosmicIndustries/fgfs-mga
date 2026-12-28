"""Small, read-only adapters for FlightGear add-ons that have local integration surfaces.

Runtime telemetry continues to arrive over the managed UDP protocol. This
module handles files which are not part of the FlightGear property tree, such
as Red Griffin ATC's user configuration.
"""
from __future__ import annotations

import xml.etree.ElementTree as ET
from pathlib import Path


RED_GRIFFIN_CONFIG = Path.home() / ".fgfs" / "Export" / "RedGriffinATC-config.xml"


def red_griffin_config_status(path: str | Path | None = None) -> dict:
    """Read Red Griffin ATC's local config without modifying it or assuming it is running."""
    target = Path(path).expanduser() if path else RED_GRIFFIN_CONFIG
    target = target.resolve()
    result = {
        "found": False,
        "readable": False,
        "path": str(target),
        "callsign": "",
        "aircraft_type": "",
        "modified": "",
        "status": "NOT CONFIGURED",
        "message": "Red Griffin ATC config not found. Start the launcher with add-ons enabled to create it.",
    }
    if not target.is_file():
        return result

    result["found"] = True
    try:
        root = ET.parse(target).getroot()
    except (OSError, ET.ParseError) as exc:
        result.update({
            "status": "CONFIG ERROR",
            "message": f"Configuration exists but could not be read: {exc}",
        })
        return result

    def get_value(name: str) -> str:
        node = root.find(f".//{name}")
        if node is None or node.text is None:
            return ""
        return node.text.strip()

    try:
        modified = target.stat().st_mtime
    except OSError:
        modified = None

    import datetime
    result.update({
        "readable": True,
        "callsign": get_value("callsign"),
        "aircraft_type": get_value("aircraft-type"),
        "modified": datetime.datetime.fromtimestamp(modified).astimezone().isoformat(timespec="seconds")
                    if modified is not None else "",
        "status": "CONFIGURED",
        "message": "Configuration loaded. This verifies the local settings file, not the Red Griffin runtime connection.",
    })
    return result
