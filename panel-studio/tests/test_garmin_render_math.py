"""Qt-free regression tests for FlightGear G1000 SVG display math."""
import xml.etree.ElementTree as ET

import pytest

from backend.garmin_trainer import _apply_g1000_altitude_display


@pytest.mark.parametrize(
    ("altitude", "alt_lint_offset", "alt_tape_offset", "expected_window"),
    [
        (12050.0, "translate(0,28.688)", "translate(0,62.000)", "120"),
        (-50.0, "translate(0,-28.688)", "translate(0,-62.000)", "-   1"),
    ],
)
def test_g1000_altitude_display_applies_each_transform_once(
    altitude, alt_lint_offset, alt_tape_offset, expected_window
):
    root = ET.Element("svg")
    ids = [
        "PFDInstrumentsAltLint00011",
        "PFDInstrumentsLintAlt",
        "PFDInstrumentsSelectedALT-bug",
        "PFDInstrumentsAltitude-Trend-Indicator",
    ]
    for place in range(1, 7):
        ids.extend((
            f"PFDInstrumentsAltSmallU{place}",
            f"PFDInstrumentsAltSmallD{place}",
        ))
    index = {}
    for element_id in ids:
        node = ET.SubElement(root, "g", {"id": element_id})
        index[element_id] = node

    text_values = {}

    def put(key, value):
        text_values[key] = value

    _apply_g1000_altitude_display(
        index,
        altitude,
        selected_altitude=13000.0,
        put=put,
    )

    assert text_values["Alt11100"] == expected_window
    assert index["PFDInstrumentsAltLint00011"].get("transform").count("translate(") == 1
    assert alt_tape_offset in index["PFDInstrumentsAltLint00011"].get("transform")
    assert index["PFDInstrumentsLintAlt"].get("transform").count("translate(") == 1
    assert alt_lint_offset in index["PFDInstrumentsLintAlt"].get("transform")
    assert index["PFDInstrumentsSelectedALT-bug"].get("transform").count("translate(") == 1
    assert "translate(0,-170.100)" in index["PFDInstrumentsSelectedALT-bug"].get("transform")
    assert index["PFDInstrumentsAltitude-Trend-Indicator"].get("transform").count("scale(") == 1
    assert len([key for key in text_values if key.startswith("AltBigU")]) == 6
