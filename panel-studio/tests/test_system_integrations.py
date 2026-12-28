import xml.etree.ElementTree as ET
import re
from pathlib import Path

from backend.system_integrations import red_griffin_config_status


def test_red_griffin_config_is_read_without_modification(tmp_path):
    config = tmp_path / "RedGriffinATC-config.xml"
    source = '''<?xml version="1.0"?>
<PropertyList>
  <callsign type="string">N0MGA</callsign>
  <aircraft-type type="string">Small single engine</aircraft-type>
</PropertyList>
'''
    config.write_text(source, encoding="utf-8")

    status = red_griffin_config_status(config)

    assert status["found"] is True
    assert status["readable"] is True
    assert status["callsign"] == "N0MGA"
    assert status["aircraft_type"] == "Small single engine"
    assert status["status"] == "CONFIGURED"
    assert config.read_text(encoding="utf-8") == source


def test_red_griffin_config_missing_is_not_reported_as_running(tmp_path):
    status = red_griffin_config_status(tmp_path / "missing.xml")

    assert status["found"] is False
    assert status["readable"] is False
    assert status["status"] == "NOT CONFIGURED"
    assert "not found" in status["message"].lower()


def test_red_griffin_malformed_config_is_reported(tmp_path):
    config = tmp_path / "broken.xml"
    config.write_text("<PropertyList><callsign>N0MGA", encoding="utf-8")

    status = red_griffin_config_status(config)

    assert status["found"] is True
    assert status["readable"] is False
    assert status["status"] == "CONFIG ERROR"


def test_mod_workspace_buttons_and_telemetry_bindings_resolve():
    root = Path(__file__).resolve().parents[2]
    qml = (root / "qml" / "Main.qml").read_text(encoding="utf-8")
    bridge = (root / "backend" / "bridge.py").read_text(encoding="utf-8")
    core = (root / "backend" / "avionics_core.py").read_text(encoding="utf-8")

    bridge_methods = set(re.findall(r"^\s*def\s+([A-Za-z_]\w*)\s*\(", bridge, re.M))
    bridge_signals = set(re.findall(r"^\s*([A-Za-z_]\w*)\s*=\s*Signal\(", bridge, re.M))
    qml_references = set(re.findall(r"appBridge\.([A-Za-z_]\w*)", qml))
    assert not (qml_references - bridge_methods - bridge_signals)

    qml_signal_keys = set(re.findall(r'signalKey:\s*"([^"]+)"', qml))
    core_signal_keys = set(re.findall(r'SignalSpec\("([^"]+)"', core))
    assert qml_signal_keys <= core_signal_keys

    for label in ("Overview", "Aircraft Library", "Source Explorer", "Cockpit Studio",
                  "Instrument Catalog", "Panel Trainer", "Systems Graph", "Live Preview",
                  "Livery Studio", "Mod Integrations"):
        assert f'label: "{label}"' in qml
    for tab in ("ENGINE / ELECTRICAL", "FDLAS", "WEATHER RADAR", "RED GRIFFIN ATC"):
        assert tab in qml

    for action in ("refreshRedGriffinStatus", "openRedGriffinConfig",
                   "openFdlasRecordings", "openModDocumentation",
                   "prepareLiveProtocol"):
        assert f"def {action}(" in bridge
