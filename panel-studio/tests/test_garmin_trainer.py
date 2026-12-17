import base64

import pytest
from PySide6.QtCore import QByteArray
from PySide6.QtGui import QGuiApplication, QImage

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
