"""Cockpit profiles, display-style checks and 3D profile discovery for every aircraft variant (0.6.0)."""
from pathlib import Path

from backend.cockpit_3d import discover_model_profiles, resolve_fg_path
from backend.cockpit_profiles import build_profile, check_style, load_styles, suggested_styles, display_profile_layout

ENGINE = '<piston_engine name="o360"/>'


def _write(path: Path, text: str):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _twin(tmp_path, eis=None):
    ac = tmp_path / "Aircraft" / "Twin"
    _write(ac / "Engines" / "o360.xml", ENGINE)
    _write(ac / "twin-jsb.xml", '<fdm_config><propulsion><engine file="o360"/><engine file="o360"/>'
                               '</propulsion></fdm_config>')
    _write(ac / "Models" / "twin.xml", "<PropertyList><path>twin.ac</path></PropertyList>")
    _write(ac / "Models" / "twin.ac", "AC3Db\n")
    glass = ""
    if eis:
        glass = (f"<cosmic><glass><mfd>true</mfd><eis>{eis}</eis></glass></cosmic>"
                 "<nasal><cosmic_glass><file>Aircraft/Twin/Models/Cosmic-G500/glass.nas</file></cosmic_glass></nasal>")
    _write(ac / "twin-set.xml", "<PropertyList><sim><description>Twin</description><flight-model>jsb</flight-model>"
                                "<aero>twin-jsb</aero><model><path>Aircraft/Twin/Models/twin.xml</path></model></sim>"
                                f"{glass}</PropertyList>")
    return ac


def test_twin_piston_profile_reads_both_engines(tmp_path):
    ac = _twin(tmp_path, eis="twin")
    prof = build_profile(ac / "twin-set.xml")
    assert prof["engineCount"] == 2 and prof["engineKinds"] == ["piston", "piston"]
    assert prof["role"] == "piston-twin"
    assert prof["displaySuite"] == "fg1000-pfd-mfd-twin-eis"
    assert prof["engines"][1]["properties"]["rpm"] == "/engines/engine[1]/rpm"


def test_g1000_style_needs_the_two_engine_strip_on_a_twin(tmp_path):
    styles = load_styles()
    plain = build_profile(_twin(tmp_path / "a") / "twin-set.xml")
    twin_eis = build_profile(_twin(tmp_path / "b", eis="twin") / "twin-set.xml")
    assert not check_style(plain, styles["g1000-nxi-style"])["fits"]
    assert check_style(twin_eis, styles["g1000-nxi-style"])["fits"]


def test_axis_style_refuses_onboard_radar(tmp_path):
    styles = load_styles()
    prof = build_profile(_twin(tmp_path, eis="twin") / "twin-set.xml")
    assert check_style(prof, styles["axis-style"])["fits"]
    radar = check_style(prof, styles["axis-style"], want_radar=True)
    assert not radar["fits"] and "radar" in radar["reasons"][0]
    assert "axis-style" not in suggested_styles(prof, styles, want_radar=True)


def test_g3000_style_is_not_offered_for_a_piston_twin(tmp_path):
    styles = load_styles()
    prof = build_profile(_twin(tmp_path) / "twin-set.xml")
    assert "g3000-style" not in suggested_styles(prof, styles)


def test_selectable_engine_package_counts_one_engine(tmp_path):
    ac = tmp_path / "Aircraft" / "c172x"
    _write(ac / "Engines" / "io320.xml", ENGINE)
    _write(ac / "Engines" / "io360.xml", ENGINE)
    _write(ac / "c172x.xml", '<fdm_config><propulsion><engine file="io320"/><engine file="io360"/></propulsion></fdm_config>')
    _write(ac / "c172x-set.xml", "<PropertyList><sim><flight-model>jsb</flight-model><aero>c172x</aero></sim>"
                                 "<controls><engines><active-engine>1</active-engine></engines></controls></PropertyList>")
    prof = build_profile(ac / "c172x-set.xml")
    assert prof["engineCount"] == 1 and prof["engines"][0]["index"] == 1
    assert prof["role"] == "piston-single"


def test_variant_inheriting_its_model_from_an_include_is_offered(tmp_path):
    ac = _twin(tmp_path)
    _write(ac / "twin-float-set.xml", '<PropertyList include="twin-set.xml"><sim><variant-of>twin</variant-of></sim></PropertyList>')
    names = sorted(Path(p["setFile"]).name for p in discover_model_profiles(str(ac)))
    assert names == ["twin-float-set.xml", "twin-set.xml"]
    float_profile = [p for p in discover_model_profiles(str(ac)) if p["setFile"].endswith("twin-float-set.xml")][0]
    assert float_profile["name"] == "Twin"


def test_aircraft_paths_resolve_in_any_aircraft_folder(tmp_path):
    ac = tmp_path / "Aircraft-MGA" / "Twin"
    _write(ac / "Models" / "twin.xml", "<PropertyList/>")
    found = resolve_fg_path("Aircraft/Twin/Models/twin.xml", ac / "twin-set.xml", ac)
    assert found == (ac / "Models" / "twin.xml").resolve()


def test_style_file_is_honest_about_what_it_is():
    styles = load_styles()
    assert {"steam", "g1000-nxi-style", "g3000-style", "g2000-style", "axis-style", "cosmic-canvas"} <= set(styles)
    for style in styles.values():
        assert style["roles"] and style["engines"]["min"] <= style["engines"]["max"]
        if style["id"].endswith("-style") and style["family"] != "custom":
            assert style["sources"], f"{style['id']} must cite where its capabilities come from"
    assert styles["axis-style"]["onboard_radar"].startswith("not supported")


def test_g5000h_rotorcraft_layout_profile_preserves_the_announced_four_display_layout():
    styles = load_styles()
    style = styles["g5000h-uh60-style"]
    assert style["roles"] == ["helicopter"]
    assert len(style["displays"]) == 4
    assert all(display["size_in"] == 12 and display["aspect"] == "wide" for display in style["displays"])
    assert style["implementation_status"] == "layout-profile-only"
    assert style["sources"]
    profile = {"role": "helicopter", "engineCount": 2, "displaySuite": "analog"}
    assert check_style(profile, style)["fits"]
    assert "aircraft/program-specific" in style["onboard_radar"]


def test_cross_oem_display_profiles_preserve_source_scoped_layout_facts():
    styles = load_styles()
    expected = {
        "honeywell-anthem-style",
        "honeywell-primus-epic-pc24-style",
        "honeywell-primus-apex-style",
        "collins-pro-line-fusion-style",
        "universal-insight-style",
        "genesys-avionics-suite-style",
        "thales-meghas-style",
        "thales-flytx-guepard-style",
        "astronautics-badger-pro-plus-style",
    }
    assert expected <= set(styles)
    for style_id in expected:
        style = styles[style_id]
        assert style["implementation_status"] == "layout-profile-only"
        assert style["sources"], f"{style_id} must retain manufacturer sources"
        assert style["roles"] and style["engines"]["min"] <= style["engines"]["max"]

    epic = styles["honeywell-primus-epic-pc24-style"]
    assert len(epic["displays"]) == 4
    assert all(display["size_in"] == 12 for display in epic["displays"])

    apex = styles["honeywell-primus-apex-style"]
    assert sum(display["role"].endswith("PFD") for display in apex["displays"]) == 2
    assert sum(display["role"].endswith("MFD") for display in apex["displays"]) == 2
    assert apex["displays"][-1]["optional"] is True
    assert apex["displays"][0]["size_options_in"] == [10.4, 15]

    fusion = styles["collins-pro-line-fusion-style"]
    assert len(fusion["displays"]) == 3
    assert fusion["displays"][0]["size_options_in"] == [14, 15]
    assert set(fusion["input"]) == {"touchscreen", "trackball / cursor interface"}

    insight = styles["universal-insight-style"]
    assert insight["displays"][0]["image_size_in"] == {"width": 8.29, "height": 6.21}
    assert insight["displays"][0]["size_in"] is None

    genesys = styles["genesys-avionics-suite-style"]
    assert {item["model"] for item in genesys["model_notes"]} == {"IDU-1380", "IDU-680", "IDU-450"}

    meghas = styles["thales-meghas-style"]
    assert meghas["roles"] == ["helicopter"]
    assert "VEMD" in meghas["displays"][0]["role"]
    assert "fixed screen count" in meghas["display_count_note"]

    flytx = styles["thales-flytx-guepard-style"]
    assert flytx["aircraft_reference"] == "Airbus H160 / French Guépard programme"
    assert flytx["engines"] == {"min": 2, "max": 2}

    badger = styles["astronautics-badger-pro-plus-style"]
    assert badger["displays"][0]["physical_format_in"] == {"width": 8, "height": 6}
    assert "screen count and role assignment vary" in badger["display_count_note"]


def test_thales_iesi_is_a_standby_lru_not_a_primary_display_suite():
    styles = load_styles()
    style = styles["thales-iesi-helicopter-standby-style"]
    assert style["roles"] == ["helicopter"]
    assert len(style["displays"]) == 1
    display = style["displays"][0]
    assert display["housing"] == "3-ATI / ARINC 408A"
    assert display["active_area_in"] == {"width": 2.44, "height": 2.44}
    assert display["resolution_px"] == {"width": 480, "height": 480}
    assert "backup attitude / artificial horizon" in style["features"]
    assert "optional VOR and dual NAV presentation" in style["features"]
    assert style["implementation_status"] == "layout-profile-only"
    assert style["sources"]


def test_boeing_bfms_profile_keeps_the_optional_tcdu_separate():
    styles = load_styles()
    style = styles["boeing-bfms-tcdu-737-style"]
    assert style["aircraft_reference"] == "Boeing 737 MAX and Next-Generation 737"
    assert style["displays"][0]["size_in"] is None
    assert "optional touchscreen TCDU" in style["input"]
    assert "existing aircraft CDU" in style["displays"][0]["role"]
    assert style["implementation_status"] == "layout-profile-only"
    assert len(style["sources"]) == 2


def test_oem_display_profile_layout_returns_editable_placeholders_without_inventing_counts():
    styles = load_styles()
    four = display_profile_layout(styles["g5000h-uh60-style"], 1120, 720)
    assert len(four) == 4
    assert [item["role"] for item in four] == [
        "Pilot PFD", "Copilot PFD", "Pilot MFD", "Copilot MFD"
    ]
    assert all(item["width"] > 0 and item["height"] > 0 for item in four)
    assert all(0 <= item["x"] and item["x"] + item["width"] <= 1120 for item in four)
    assert all(0 <= item["y"] and item["y"] + item["height"] <= 720 for item in four)
    apex = display_profile_layout(styles["honeywell-primus-apex-style"], 1120, 720)
    assert len(apex) == 4
    assert apex[-1]["optional"] is True
    # Family-level profiles which publish no fixed screen count must not get fabricated screens.
    assert display_profile_layout(styles["honeywell-anthem-style"]) == []
    assert display_profile_layout(styles["thales-flytx-guepard-style"]) == []
