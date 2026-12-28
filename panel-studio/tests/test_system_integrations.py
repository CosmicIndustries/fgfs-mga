import xml.etree.ElementTree as ET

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
