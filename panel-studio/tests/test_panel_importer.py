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


def test_panel_parameter_aliases_resolve_native_instrument_positions(tmp_path):
    aircraft = tmp_path / "AliasAircraft"
    panels = aircraft / "Panels"
    instruments = aircraft / "Instruments"
    panels.mkdir(parents=True)
    instruments.mkdir()
    (instruments / "gauge.xml").write_text(
        "<PropertyList><name>Gauge</name><w-base>80</w-base><h-base>80</h-base></PropertyList>",
        encoding="utf-8",
    )
    panel = panels / "panel.xml"
    panel.write_text(
        """<PropertyList><name>Alias Panel</name><w>400</w><h>200</h>
        <params><col-1>120</col-1><row-1>150</row-1></params>
        <instruments><instrument include="../Instruments/gauge.xml">
        <name>Gauge</name><x alias="../../../params/col-1"/>
        <y alias="../../../params/row-1"/><w>80</w><h>80</h>
        </instrument></instruments></PropertyList>""",
        encoding="utf-8",
    )
    comps, meta, diagnostics = import_panel(str(panel), str(aircraft))
    assert len(comps) == 1
    assert comps[0]["x"] == 80
    assert comps[0]["y"] == 10
    assert meta["missing_positions"] == 0


def test_flightgear_root_relative_absolute_instrument_reference_resolves(tmp_path, monkeypatch):
    aircraft_root = tmp_path / "Aircraft"
    aircraft = aircraft_root / "TestAircraft"
    fg_root = tmp_path / "fgdata"
    (aircraft / "Panels").mkdir(parents=True)
    (fg_root / "Aircraft" / "Instruments").mkdir(parents=True)
    definition = fg_root / "Aircraft" / "Instruments" / "fps.xml"
    definition.write_text("<PropertyList><name>FPS</name></PropertyList>", encoding="utf-8")
    panel = aircraft / "Panels" / "panel.xml"
    panel.write_text(
        """<PropertyList><w>100</w><h>100</h><instruments>
        <instrument include="/Aircraft/Instruments/fps.xml"><name>FPS</name>
        <x>20</x><y>20</y></instrument></instruments></PropertyList>""",
        encoding="utf-8",
    )
    monkeypatch.setenv("FG_ROOT", str(fg_root))
    comps, meta, diagnostics = import_panel(str(panel), str(aircraft))
    assert comps[0]["source"]["definition_file"] == str(definition.resolve())
    assert meta["unresolved_definitions"] == 0
