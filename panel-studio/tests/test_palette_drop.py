"""Cockpit palette drag-and-drop: a catalogue instrument dropped on the 2D panel lands centred on the drop point."""
import os

from PySide6.QtCore import QCoreApplication

from backend.bridge import AppBridge


def _bridge(tmp_path):
    os.environ["FG_ROOT"] = str(tmp_path / "fgdata")
    QCoreApplication.instance() or QCoreApplication([])
    bridge = AppBridge(str(tmp_path / "Aircraft"))
    bridge._catalog_items = [{
        "id": "asi", "name": "Airspeed Indicator", "path": "Instruments/asi.xml",
        "width": 120, "height": 100, "previewUrl": "file:///asi.png", "propertyPaths": [],
    }]
    return bridge


def test_drop_centres_instrument_on_drop_point(tmp_path):
    bridge = _bridge(tmp_path)
    before = len(bridge._project.components)
    bridge.addCatalogItemAt("asi", 400.0, 300.0)
    assert len(bridge._project.components) == before + 1
    added = bridge._project.components[-1]
    assert (added.x, added.y, added.width, added.height) == (340.0, 250.0, 120.0, 100.0)
    assert added.name == "Airspeed Indicator"
    assert bridge._catalog_drop_position is None


def test_drop_near_edge_stays_on_panel(tmp_path):
    bridge = _bridge(tmp_path)
    bridge.addCatalogItemAt("asi", 10.0, 5.0)
    added = bridge._project.components[-1]
    assert (added.x, added.y) == (0.0, 0.0)


def test_plain_add_keeps_grid_placement(tmp_path):
    bridge = _bridge(tmp_path)
    bridge.addCatalogItem("asi")
    added = bridge._project.components[-1]
    assert added.x >= 36 and added.y >= 36
