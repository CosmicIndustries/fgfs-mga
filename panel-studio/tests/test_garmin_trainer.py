import base64

import pytest
import xml.etree.ElementTree as ET
from PySide6.QtCore import QByteArray
from PySide6.QtGui import QGuiApplication, QImage

import backend.garmin_trainer as garmin_trainer
from backend.garmin_trainer import DEFAULT_GNS530_STATE, render_gns530_data_url


@pytest.fixture(scope="module", autouse=True)
def qt_gui_app():
    app = QGuiApplication.instance() or QGuiApplication([])
    yield app


def _decode_png(data_url):
    assert data_url.startswith("data:image/png;base64,")
    raw = base64.b64decode(data_url.split(",", 1)[1])
    image = QImage.fromData(QByteArray(raw), "PNG")
    assert not image.isNull()
    return image, raw


def test_gns530_renderer_uses_native_screen_resolution():
    image, _ = _decode_png(render_gns530_data_url(DEFAULT_GNS530_STATE))
    assert image.width() == 320
    assert image.height() == 240


def test_gns530_pages_render_distinct_screen_states():
    urls = []
    for page in ("NAV", "DIRECT TO", "FLIGHT PLAN", "MENU", "OBS", "MSG", "VNAV", "PROCEDURES"):
        state = dict(DEFAULT_GNS530_STATE)
        state["page"] = page
        urls.append(render_gns530_data_url(state))
    assert all(url.startswith("data:image/png;base64,") for url in urls)
    assert len(set(urls)) == len(urls)


def test_gns530_power_off_has_separate_screen_state():
    on_url = render_gns530_data_url(DEFAULT_GNS530_STATE)
    off_state = dict(DEFAULT_GNS530_STATE)
    off_state["powered"] = False
    off_url = render_gns530_data_url(off_state)
    assert on_url != off_url
    image, _ = _decode_png(off_url)
    assert image.size().width() == 320


def test_gns530_waypoint_and_frequency_state_change_render():
    default_url = render_gns530_data_url(DEFAULT_GNS530_STATE)
    modified = dict(DEFAULT_GNS530_STATE)
    modified.update({
        "page": "DIRECT TO",
        "waypoint": "KCRG",
        "com_standby": "124.875",
        "nav_standby": "110.70",
        "cursor_digit": 2,
    })
    assert render_gns530_data_url(modified) != default_url



@pytest.mark.parametrize(
    ("altitude", "expected_lint_offset"),
    [(12050.0, "translate(0,28.688)"), (-50.0, "translate(0,-28.688)")],
)
def test_g1000_altitude_rollers_receive_single_transform(
    tmp_path, monkeypatch, altitude, expected_lint_offset
):
    svg_path = tmp_path / "pfd.svg"
    svg_path.write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="768">'
        '<g id="PFDInstrumentsAltLint00011"/>'
        '<g id="PFDInstrumentsLintAlt"/>'
        '<g id="PFDInstrumentsSelectedALT-bug"/>'
        '</svg>',
        encoding="utf-8",
    )
    captured = {}
    original_tostring = ET.tostring

    def capture_svg(root, *args, **kwargs):
        data = original_tostring(root, *args, **kwargs)
        captured["svg"] = data
        return data

    monkeypatch.setattr(garmin_trainer.ET, "tostring", capture_svg)
    state = dict(garmin_trainer.DEFAULT_G1000_PFD_STATE)
    state.update({"altitude": altitude, "selectedAltitude": 13000.0})

    image_url = garmin_trainer.render_g1000_pfd_data_url(svg_path, state)
    assert image_url.startswith("data:image/png;base64,")
    rendered_svg = ET.fromstring(captured["svg"])
    elements = {node.attrib.get("id"): node for node in rendered_svg.iter()}
    altitude_roller = elements["PFDInstrumentsAltLint00011"].attrib["transform"]
    altitude_lint = elements["PFDInstrumentsLintAlt"].attrib["transform"]
    selected_altitude_bug = elements["PFDInstrumentsSelectedALT-bug"].attrib["transform"]

    assert altitude_roller.count("translate(") == 1
    assert altitude_lint.count("translate(") == 1
    assert expected_lint_offset in altitude_lint
    assert selected_altitude_bug.count("translate(") == 1
    assert "translate(0,-170.100)" in selected_altitude_bug
