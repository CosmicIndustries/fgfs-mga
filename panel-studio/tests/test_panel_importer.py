from pathlib import Path
from backend.panel_importer import discover_panels, import_panel


def test_modern_panel_autoload_imports_real_components(tmp_path):
    aircraft = tmp_path / "TestAircraft"
    panels = aircraft / "Panels"
    instruments = aircraft / "Instruments"
    panels.mkdir(parents=True)
    instruments.mkdir()
    (instruments / "airspeed.xml").write_text(
        """<PropertyList><name>Airspeed Indicator</name><w-base>128</w-base><h-base>128</h-base>
        <layers><layer><property>/instrumentation/airspeed-indicator/indicated-speed-kt</property></layer></layers>
        </PropertyList>""", encoding="utf-8"
    )
    (panels / "main-panel.xml").write_text(
        """<PropertyList><name>Test Panel</name><w>1024</w><h>768</h>
        <instruments><instrument include="../Instruments/airspeed.xml">
        <name>Airspeed</name><x>200</x><y>600</y><w>100</w><h>100</h>
        </instrument></instruments></PropertyList>""", encoding="utf-8"
    )

    options = discover_panels(str(aircraft))
    assert len(options) == 1
    components, metadata, diagnostics = import_panel(options[0]["path"], str(aircraft))
    assert len(components) == 1
    assert components[0]["name"] == "Airspeed"
    assert components[0]["x"] == 150
    assert components[0]["y"] == 118
    assert components[0]["properties"]["property_path"] == "/instrumentation/airspeed-indicator/indicated-speed-kt"
    assert metadata["panel_width"] == 1024
    assert metadata["panel_height"] == 768


def test_legacy_named_instrument_path_is_supported(tmp_path):
    aircraft = tmp_path / "Legacy"
    (aircraft / "Panels").mkdir(parents=True)
    (aircraft / "Instruments").mkdir()
    (aircraft / "Instruments" / "clock.xml").write_text(
        "<PropertyList><name>Clock</name><w-base>80</w-base><h-base>80</h-base></PropertyList>",
        encoding="utf-8"
    )
    (aircraft / "Panels" / "panel.xml").write_text(
        """<PropertyList><instruments><clock><path>../Instruments/clock.xml</path>
        <x>100</x><y>100</y></clock></instruments></PropertyList>""",
        encoding="utf-8"
    )
    opts = discover_panels(str(aircraft))
    assert len(opts) == 1
    comps, meta, diag = import_panel(opts[0]["path"], str(aircraft))
    assert comps[0]["name"] == "Clock"
    assert comps[0]["width"] == 80
