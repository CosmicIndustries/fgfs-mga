#!/usr/bin/env python3
"""Turn a synthetic weather-radar scenario (the JSON in aircraft/weather/README.md) into the PropertyList XML
that mga-wxradar loads in FlightGear. The JSON is checked with the same loader the Python reference uses,
so a file that the reference refuses is refused here too.

    python3 scenario_to_xml.py scenario.json scenario.xml   (the XML is written inside the current folder)
Then start FlightGear with --prop:/instrumentation/mga-wxradar/scenario-file=/full/path/scenario.xml
"""
import os
import sys
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT / "aircraft/weather"))
from flightgear_adapter import load_synthetic_scenario  # noqa: E402

FIELDS = [("cell_id", "cell-id", "string"), ("latitude_deg", "latitude-deg", "double"),
          ("longitude_deg", "longitude-deg", "double"), ("radius_m", "radius-m", "double"),
          ("base_altitude_m", "base-altitude-m", "double"), ("top_altitude_m", "top-altitude-m", "double"),
          ("reflectivity_dbz", "reflectivity-dbz", "double"),
          ("attenuation_db_per_km", "attenuation-db-per-km", "double"), ("hydrometeor", "hydrometeor", "string")]


def to_xml(scenario) -> str:
    out = ['<?xml version="1.0" encoding="UTF-8"?>',
           "<!-- Synthetic weather-radar training scenario for mga-wxradar. Not real weather. -->",
           "<PropertyList>",
           '  <schema-version type="int">1</schema-version>',
           '  <source type="string">synthetic</source>',
           f'  <scenario-id type="string">{escape(scenario.scenario_id)}</scenario-id>',
           f'  <description type="string">{escape(scenario.description)}</description>']
    for i, cell in enumerate(scenario.cells):
        out.append(f'  <cell n="{i}">')
        for attr, tag, kind in FIELDS:
            value = getattr(cell, attr)
            text = escape(value) if kind == "string" else repr(float(value))
            out.append(f'    <{tag} type="{kind}">{text}</{tag}>')
        out.append("  </cell>")
    out.append("</PropertyList>")
    return "\n".join(out) + "\n"


def out_path(name):
    """The XML goes only to a .xml file inside the folder the tool was started from."""
    base = os.path.realpath(os.getcwd())
    out = os.path.realpath(os.path.join(base, name))
    if not out.startswith(base + os.sep) or not out.endswith(".xml"):
        raise SystemExit(f"not writing {name}: give a .xml file inside the current folder")
    return out


def main(argv):
    if len(argv) != 3:
        raise SystemExit(__doc__)
    scenario = load_synthetic_scenario(argv[1])
    with open(out_path(argv[2]), "w", encoding="utf-8") as fh:
        fh.write(to_xml(scenario))
    print(f"{argv[2]}: {len(scenario.cells)} cells")


if __name__ == "__main__":
    main(sys.argv)
