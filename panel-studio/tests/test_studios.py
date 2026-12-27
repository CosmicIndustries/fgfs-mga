"""MGA Studio's studios: Weather, Model, Hangar and Demo logic, and what fgfs-mga gets from them (no Qt)."""
import gzip
import json
import math
import os
import subprocess
import sys
import time
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
REPO = ROOT.parent
sys.path.insert(0, str(ROOT))

from backend.studios import weather, model, hangar, demos, store  # noqa: E402


@pytest.fixture(autouse=True)
def homes(tmp_path, monkeypatch):
    monkeypatch.setenv("XDG_CONFIG_HOME", str(tmp_path / "config"))
    monkeypatch.setenv("XDG_CACHE_HOME", str(tmp_path / "cache"))
    weather._NAV_CACHE.clear()
    return tmp_path


# ----------------------------------------------------------------------------------------- METAR

REAL = "METAR KEZM 261615Z AUTO 00000KT 10SM CLR 08/M02 A3055 RMK AO2"   # the board's log, Dec 26 2026


def test_decode_the_boards_kezm_report():
    d = weather.decode_metar(REAL)
    assert (d["station"], d["time"], d["auto"]) == ("KEZM", "261615Z", True)
    assert (d["wind_kt"], d["vis_sm"], d["clouds"], d["temp_c"], d["dew_c"]) == (0, 10.0, [], 8, -2)
    assert d["altim_inhg"] == 30.55 and d["altim_hpa"] == 1035
    assert d["category"] == "VFR" and d["unknown"] == []
    assert d["summary"].startswith("wind calm; visibility 10 SM; sky clear; 8°C dew point -2°C")


def test_decode_ifr_gusts_fractions_and_weather():
    d = weather.decode_metar("SPECI KMCN 261953Z 24015G27KT 210V270 1 1/2SM -TSRA BR FEW008 BKN012CB OVC030 22/21 A2981")
    assert (d["wind_dir"], d["wind_kt"], d["gust_kt"], d["var_from"], d["var_to"]) == (240, 15, 27, 210, 270)
    assert d["vis_sm"] == 1.5 and d["weather"] == ["-TSRA", "BR"]
    assert d["weather_text"] == ["light thunderstorm rain", "mist"]
    assert d["ceiling_ft"] == 1200 and d["clouds"][1] == {"cover": "BKN", "ft": 1200, "type": "CB"}
    assert d["category"] == "IFR"


def test_flight_categories_at_the_faa_edges():
    fc = weather.flight_category
    assert fc(None, 10) == "VFR" and fc(3100, 6) == "VFR"
    assert fc(3000, 10) == "MVFR" and fc(5000, 5) == "MVFR"
    assert fc(999, 10) == "IFR" and fc(5000, 2.5) == "IFR"
    assert fc(400, 10) == "LIFR" and fc(None, 0.75) == "LIFR"


def test_metric_report():
    d = weather.decode_metar("METAR EGLL 261550Z 25010MPS 9999 SCT040 Q1012")
    assert d["wind_kt"] == round(10 * 1.943844) and d["vis_sm"] == 10.0 and d["altim_hpa"] == 1012


def test_build_then_decode_round_trip():
    f = {"station": "kezm", "wind_dir": 290, "wind_kt": 15, "gust_kt": 25, "vis_sm": 1.5, "weather": ["-RA", "BR"],
         "clouds": [{"cover": "OVC", "ft": 3000}, {"cover": "BKN", "ft": 1200, "type": "CB"}],
         "temp_c": -3, "dew_c": -5, "altim_inhg": 29.92, "epoch": 1798300800}
    m = weather.build_metar(f)
    assert m == "METAR KEZM %s 29015G25KT 1 1/2SM -RA BR BKN012CB OVC030 M03/M05 A2992" % time.strftime("%d%H%MZ", time.gmtime(1798300800))
    d = weather.decode_metar(m)
    assert d["unknown"] == [] and d["category"] == "IFR" and d["gust_kt"] == 25 and d["temp_c"] == -3


@pytest.mark.parametrize("bad", [
    {"station": "KEZ1X"}, {"wind_kt": 10, "gust_kt": 8, "wind_dir": 90}, {"weather": ["XX"]},
    {"temp_c": 5, "dew_c": 9}, {"altim_inhg": 33}, {"clouds": [{"cover": "LOTS", "ft": 1000}]}])
def test_builder_refuses_what_isnt_a_metar(bad):
    with pytest.raises(ValueError):
        weather.build_metar(dict({"station": "KEZM"}, **bad))


def test_every_preset_builds_and_decodes_cleanly():
    for p in weather.PRESETS:
        d = weather.decode_metar(weather.build_metar(dict(p, station="KEZM")))
        assert d["unknown"] == [], p["id"]
    assert weather.decode_metar(weather.build_metar(dict(weather.PRESETS[3], station="KEZM")))["category"] == "LIFR"


# ----------------------------------------------------------------------------------------- sources and offline

def test_metar_source_order_cache_and_offline():
    calls = []

    def net(url):
        calls.append(url)
        if "api/data" in url:
            return 0, "not reached: blocked"
        if "api/site" in url:
            return 200, REAL + "\n"
        raise AssertionError("tgftp asked after a source answered")
    r = weather.fetch_metar("kezm", net)
    assert r["live"] and r["source"] == "aviationweather.gov" and r["raw"] == REAL
    assert [c.split("?")[0] for c in calls] == ["https://aviationweather.gov/api/data/metar",
                                                 "https://aviationweather.gov/api/site/metar"]
    off = weather.fetch_metar("KEZM", None, offline=True)
    assert not off["live"] and off["raw"] == REAL and "saved report" in off["note"] and off["age"] < 60
    dead = weather.fetch_metar("KEZM", lambda u: (0, "not reached: no network"))
    assert dead["raw"] == REAL and "no network" in dead["note"]
    assert weather.fetch_metar("KMCN", lambda u: (0, "x"))["raw"] == ""


def test_a_report_for_another_station_is_not_taken():
    r = weather.fetch_metar("KEZM", lambda u: (200, "METAR KMCN 261615Z 00000KT 10SM CLR 08/M02 A3055"))
    assert r["raw"] == "" and "no report for KEZM" in r["note"]


def test_taf_split_into_change_groups():
    body = ("TAF KMCN 261720Z 2618/2718 24010KT P6SM SCT050 FM262200 22006KT P6SM BKN040 "
            "TEMPO 2702/2706 3SM -SHRA BKN025 PROB30 2710/2714 2SM BR BECMG 2714/2716 VRB03KT")
    lines = weather.fetch_taf("KMCN", lambda u: (200, body))["lines"]
    assert lines[0].startswith("TAF KMCN 261720Z") and lines[1].startswith("FM262200")
    assert [ln.split()[0] for ln in lines[2:]] == ["TEMPO", "PROB30", "BECMG"]
    assert weather.fetch_taf("KMCN", None, offline=True)["lines"] == lines


def test_station_position_from_json_then_cached():
    js = json.dumps([{"icaoId": "KEZM", "lat": 32.2165, "lon": -83.1287, "name": "Eastman/Heart of Georgia Rgnl", "rawOb": REAL}])
    i = weather.station_info("KEZM", lambda u: (200, js))
    assert (i["lat"], i["lon"], i["source"]) == (32.2165, -83.1287, "aviationweather.gov")
    assert weather.station_info("KEZM", None, offline=True)["name"].startswith("Eastman")


def test_station_position_from_flightgears_threshold_file(tmp_path):
    p = tmp_path / "fg" / "Airports" / "K" / "E" / "Z" / "KEZM.threshold.xml"
    p.parent.mkdir(parents=True)
    p.write_text("<PropertyList><runway><threshold><lat>32.20</lat><lon>-83.13</lon></threshold>"
                 "<threshold><lat>32.23</lat><lon>-83.12</lon></threshold></runway></PropertyList>")
    i = weather.station_info("KEZM", lambda u: (0, "x"), fg_root=str(tmp_path / "fg"))
    assert abs(i["lat"] - 32.215) < 1e-9 and abs(i["lon"] + 83.125) < 1e-9 and i["source"] == "FlightGear airport data"


# ----------------------------------------------------------------------------------------- winds aloft

FIX = REPO / "launcher" / "sky" / "tests" / "fixtures" / "windtemp-sample.txt"


def _fake_fg(tmp_path):
    fg = tmp_path / "fg"
    (fg / "Navaids").mkdir(parents=True)
    rows = [("ATL", 33.629, -84.435), ("MCN", 32.693, -83.647), ("SAV", 32.160, -81.112), ("DEN", 39.812, -104.661)]
    lines = ["I", "1200 Version", ""] + ["3 %.6f %.6f 1000 11690 130 0.0 %s X VORTAC" % (la, lo, i) for i, la, lo in rows] + ["99"]
    with gzip.open(fg / "Navaids" / "nav.dat.gz", "wt") as fh:
        fh.write("\n".join(lines) + "\n")
    return str(fg)


def _cache_fixture(now):
    c = store.launcher_cache_dir()
    c.mkdir(parents=True, exist_ok=True)
    for fc in ("06", "12", "24"):
        p = c / ("windtemp-all-%s.txt" % fc)
        p.write_text(FIX.read_text())
        os.utime(p, (now, now))


def test_winds_table_matches_mga_winds_blend(tmp_path):
    fg = _fake_fg(tmp_path)
    mod = weather._winds_module()
    assert mod is not None, "winds-aloft.py next to this Panel Studio"
    # the fixture's forecast is VALID 171800Z FOR USE 1400-2100Z: take a clock inside it
    b = mod.parse(FIX.read_text(), time.time())[0]
    now = b[1] + 3600
    _cache_fixture(now)
    t = weather.winds_table(32.2165, -83.1287, 6500, fg, offline=True, now=now)
    assert t["stations"][0].startswith("MCN") and len(t["stations"]) == 3          # DEN is out of range
    row = {r["ft"]: r for r in t["rows"]}
    # blend at 6000 ft by hand: inverse distance squared on the wind vectors of MCN, ATL/SAV
    near, _ = weather.nearest_stations(b, 32.2165, -83.1287, fg)
    u = v = w = 0
    for lv, d, _ in near[:3]:
        dd, kt = lv[6000][0], lv[6000][1]
        u += kt * math.sin(math.radians(dd)) / d ** 2; v += kt * math.cos(math.radians(dd)) / d ** 2; w += 1 / d ** 2
    want = "%03d° %d kt" % (round((math.degrees(math.atan2(u / w, v / w)) + 360) % 360) % 360, round(math.hypot(u / w, v / w)))
    assert row[6000]["blend"] == want
    assert [a["ft"] for a in t["aloft"]] == [3000, 6000, 9000, 12000, 18000]          # two below 6,500, three above
    assert "valid" in t["status"]


def test_no_forecast_outside_its_window_and_no_station_far_away(tmp_path):
    fg = _fake_fg(tmp_path)
    b = weather._winds_module().parse(FIX.read_text(), time.time())[0]
    _cache_fixture(b[1])
    late = weather.winds_table(32.2, -83.1, 3000, fg, offline=True, now=b[2] + 10)
    assert late["rows"] == [] and "no forecast is valid" in late["status"]
    far = weather.winds_table(64.0, -150.0, 3000, fg, offline=True, now=b[1] + 60, regions=["all"])
    assert far["rows"] == [] and "250 nm" in far["status"]


def test_window_is_the_same_as_mga_winds():
    lv = [3000, 6000, 9000, 12000, 18000, 24000, 30000, 34000, 39000]
    assert weather.window(lv, 0) == [3000, 6000, 9000, 12000, 18000]
    assert weather.window(lv, 20000) == [12000, 18000, 24000, 30000, 34000]
    assert weather.window(lv, 45000) == [18000, 24000, 30000, 34000, 39000]


# ----------------------------------------------------------------------------------------- next-flight plan

def test_plan_args_and_checks():
    m = weather.build_metar(dict(weather.PRESETS[1], station="KEZM"))
    p = weather.save_plan({"apply": "next", "weather": "metar", "metar": m, "winds": "custom",
                           "aloft": [{"ft": 6000, "dir": 250, "kt": 30}, {"ft": 3000, "dir": 240, "kt": 20}]})
    a = weather.plan_args(p)
    assert a[:2] == ["--disable-real-weather-fetch", "--metar=" + m]
    assert "--no-winds-aloft" in a and "--prop:bool:/environment/params/metar-updates-winds-aloft=false" in a
    assert "--prop:double:/environment/config/aloft/entry[0]/elevation-ft=3000" in a
    assert "--prop:double:/environment/config/aloft/entry[1]/wind-speed-kt=30" in a
    assert "--prop:double:/environment/config/aloft/entry[4]/elevation-ft=9000" in a     # padded, same wind as the top
    assert weather.plan_args(dict(p, apply="off")) == []
    assert weather.plan_args({"apply": "always", "weather": "live", "winds": "flightgear"}) == ["--no-winds-aloft"]
    for bad in [{"apply": "sometimes", "weather": "live", "winds": "noaa"},
                {"apply": "next", "weather": "metar", "metar": "METAR KEZM 261615Z 00000KT 10SM CLR 08/M02 A3055 --prop:/x=1", "winds": "noaa"},
                {"apply": "next", "weather": "live", "winds": "custom", "aloft": [{"ft": 3000, "dir": 1, "kt": 1}]},
                {"apply": "next", "weather": "live", "winds": "custom", "aloft": [{"ft": 3000, "dir": 1, "kt": 999}, {"ft": 6000, "dir": 1, "kt": 1}]}]:
        with pytest.raises(ValueError):
            weather.validate_plan(bad)


def _tool(*args, env=None):
    return subprocess.run([sys.executable, str(ROOT / "tools" / "studio_args.py"), *args], capture_output=True, text=True,
                          env=dict(os.environ, **(env or {})))


def test_studio_args_tool_next_flight_only_once():
    m = weather.build_metar(dict(weather.PRESETS[0], station="KEZM"))
    weather.save_plan({"apply": "next", "weather": "metar", "metar": m, "winds": "noaa"})
    peek = _tool("weather", "--peek")
    assert peek.returncode == 0 and peek.stdout.splitlines() == ["--disable-real-weather-fetch", "--metar=" + m]
    first = _tool("weather")
    assert first.stdout.splitlines() == peek.stdout.splitlines()
    assert _tool("weather").stdout.strip() == ""                               # used up
    assert weather.load_plan()["apply"] == "off"


def test_studio_args_tool_broken_file():
    store.config_dir().mkdir(parents=True, exist_ok=True)
    weather.plan_path().write_text(json.dumps({"apply": "always", "weather": "metar", "metar": "rm -rf", "winds": "noaa"}))
    r = _tool("weather")
    assert r.returncode == 2 and r.stdout == "" and "not used" in r.stderr
    assert _tool("weather", env={"XDG_CONFIG_HOME": "/nonexistent-xyz"}).stdout == ""


# ----------------------------------------------------------------------------------------- demos

def test_demo_save_args_and_tool():
    d = demos.save({"name": "short-final", "title": "Short final at Eastman", "aircraft": "warrior", "airport": "kezm",
                    "start": "air", "altitude_ft": 1200, "airspeed_kt": 70, "offset_nm": 3, "heading_deg": "",
                    "time": "dusk", "view": "chase", "weather": "live"})
    a = demos.demo_args(d)
    assert a == ["warrior", "--airport=KEZM", "--in-air", "--altitude=1200", "--vc=70", "--offset-distance=3",
                 "--timeofday=dusk", "--prop:int:/sim/current-view/view-number=2", "--prop:string:/sim/cosmic/demo=short-final"]
    assert _tool("demo", "short-final").stdout.splitlines() == a
    assert _tool("demos").stdout.split() == ["short-final"]
    assert demos.delete("short-final") and _tool("demo", "short-final").returncode == 2


@pytest.mark.parametrize("bad", [{"name": "trap"}, {"name": "../x"}, {"aircraft": "PA28; rm"}, {"airport": "KEZM --x"},
                                 {"start": "air", "altitude_ft": 99999}, {"start": "runway", "runway": "99"},
                                 {"time": "teatime"}, {"weather": "metar", "metar": "--prop:/x=1"}])
def test_demo_refuses_anything_else(bad):
    base = {"name": "ok", "aircraft": "warrior", "airport": "KEZM", "start": "runway"}
    with pytest.raises(ValueError):
        demos.check(dict(base, **bad))


# ----------------------------------------------------------------------------------------- model test

def _ac_poly(name, pts_fg):
    """AC3D poly from FlightGear model-axis points (x aft, y right, z up) -> AC3D (x, z_fg, -y_fg)."""
    lines = ['OBJECT poly', 'name "%s"' % name, 'numvert %d' % len(pts_fg)]
    lines += ["%g %g %g" % (x, z, -y) for x, y, z in pts_fg]
    lines += ["numsurf 0", "kids 0"]
    return lines


def _plane(tmp_path):
    """A plain tricycle: nose wheel at x -2, mains at x 0 (both touch z 0), tail cone bottom at x 5, 0.8 m up."""
    ac = tmp_path / "Aircraft" / "Box"
    (ac / "Models").mkdir(parents=True)
    objs = [("fuselage", [(-3, 0, 1.0), (5, 0, 1.4), (5, 0, 0.8), (-3, 0, 0.6), (1, 0, 0.5)]),
            ("nose_wheel", [(-2, 0, 0.0), (-2, 0, 0.3)]),
            ("main_wheels", [(0, -1, 0.0), (0, 1, 0.0), (0, 1, 0.3)]),
            ("tail", [(4.5, 0, 0.9), (5, 0, 2.0)])]
    lines = ["AC3Db", 'MATERIAL "m" rgb 1 1 1  amb 0.2 0.2 0.2  emis 0 0 0  spec 0 0 0  shi 10  trans 0',
             "OBJECT world", "kids %d" % len(objs)]
    for n, p in objs:
        lines += _ac_poly(n, p)
    (ac / "Models" / "box.ac").write_text("\n".join(lines) + "\n")
    (ac / "Models" / "box.xml").write_text("<PropertyList><path>box.ac</path>"
                                           "<model><name>Interior</name><path>interior.xml</path></model></PropertyList>")
    (ac / "box-set.xml").write_text("<PropertyList><sim><description>Box</description><model><path>Models/box.xml</path>"
                                    "</model><flight-model>jsb</flight-model><aero>box</aero></sim></PropertyList>")
    return ac


def test_ground_test_finds_mains_and_the_tail_strike_angle(tmp_path):
    ac = _plane(tmp_path)
    m = model.exterior_model(str(ac / "box-set.xml"), str(ac))
    assert set(m["parts"]) == {"fuselage", "nose_wheel", "main_wheels", "tail"} and m["skipped_interior"] == 1
    r = model.ground_test(m["parts"], [0, 5, 8, 10, 12])
    assert r["pivot_x"] == 0 and r["ground_z"] == 0 and r["gear"].startswith("tricycle")
    want = math.degrees(math.atan2(0.8, 5))          # 9.09°: the fuselage's aft bottom at x 5, 0.8 m up
    assert abs(r["strike_deg"] - want) < 0.15 and r["strike_part"] == "fuselage"
    rows = {x["deg"]: x for x in r["rows"]}
    assert rows[8]["below"] == [] and rows[10]["below"] == ["fuselage"]
    assert abs(rows[5]["clearance"]["fuselage"] - (0.8 * math.cos(math.radians(5)) - 5 * math.sin(math.radians(5)))) < 1e-3
    assert abs(rows[12]["clearance"]["nose_wheel"] - 2 * math.sin(math.radians(12))) < 1e-3     # nose goes up
    png = model.side_view_png(m["parts"], tmp_path / "side.png", [0, 10], r["pivot_x"], r["ground_z"])
    from PIL import Image
    assert Image.open(png).size[0] == 1100 and Image.open(png).size[1] >= 300


def test_taildragger_pivots_on_the_mains(tmp_path):
    parts = {"fuselage": [(-1, 0, 1.0), (6, 0, 0.6)], "main_wheels": [(0, 0, 0.0)], "tail_wheel": [(6, 0, 0.0)]}
    r = model.ground_test(parts, [0])
    assert r["pivot_x"] == 0 and r["gear"].startswith("taildragger")


def test_model_offsets_are_applied(tmp_path):
    ac = _plane(tmp_path)
    (ac / "Models" / "box.xml").write_text("<PropertyList><path>box.ac</path><offsets><z-m>-0.5</z-m><pitch-deg>2</pitch-deg>"
                                           "</offsets></PropertyList>")
    m = model.exterior_model(str(ac / "box-set.xml"), str(ac))
    z = [p[2] for p in m["parts"]["nose_wheel"]]
    # nose wheel bottom (-2, 0, 0) pitched 2° nose up then lowered 0.5 m
    assert abs(min(z) - (2 * math.sin(math.radians(2)) - 0.5)) < 1e-6


# ----------------------------------------------------------------------------------------- hangar

def test_hangar_reads_the_flight_model_and_compares_real_numbers(tmp_path):
    specs = hangar.fleet_specs(REPO)
    keys = {s["key"]: s for s in specs}
    assert {"warrior", "archer"} <= set(keys)
    root = tmp_path / "Aircraft"
    pa = root / "PA28"
    (pa / "Engines").mkdir(parents=True)
    for setid, aero, hp in (("PA28-161", "pa28-161", 160), ("PA28-181", "pa28-181", 180)):
        (pa / (setid + "-set.xml")).write_text("<PropertyList><sim><flight-model>jsb</flight-model><aero>%s</aero>"
                                               "<model><path>Models/x.xml</path></model></sim></PropertyList>" % aero)
        (pa / (aero + ".xml")).write_text(
            "<fdm_config><metrics><wingarea unit='FT2'>170</wingarea></metrics><mass_balance><emptywt unit='LBS'>1500"
            "</emptywt></mass_balance><propulsion><engine file='eng%d'><thruster file='prop%d'/></engine></propulsion>"
            "</fdm_config>" % (hp, hp))
        (pa / "Engines" / ("eng%d.xml" % hp)).write_text("<piston_engine name='Lycoming %d'><maxhp>%d</maxhp></piston_engine>" % (hp, hp))
        (pa / "Engines" / ("prop%d.xml" % hp)).write_text("<propeller name='fixed'><diameter unit='IN'>74</diameter>"
                                                         "<numblades>2</numblades></propeller>")
    (pa / "Models" / "Liveries").mkdir(parents=True)
    (pa / "Models" / "Liveries" / "MGA-N0MGA.xml").write_text("<PropertyList><sim><model><livery><name>MGA N0MGA</name>"
                                                             "</livery></model></sim></PropertyList>")
    w, a = hangar.build_sheet(keys["warrior"], [root]), hangar.build_sheet(keys["archer"], [root])
    assert w["installed"] and w["hp"] == 160 and w["fdm"]["props"][0] == {"name": "fixed", "diameter_in": 74.0, "blades": 2, "kind": "fixed pitch"}
    assert w["liveries"] == [{"name": "MGA N0MGA", "file": "MGA-N0MGA"}]
    rows = {r["label"]: r for r in hangar.compare(w, a)}
    assert rows["Engine power (flight model)"]["delta"] == 20
    assert rows["Max takeoff weight"]["a"] == 2440 and rows["Max takeoff weight"]["b"] == 2550
    assert rows["Max takeoff weight"]["source_a"].startswith("PA-28-161 POH")
    assert rows["Power loading at max weight"]["a"] == round(2440 / 160, 1)
    assert hangar.fly_args(w, "MGA-N0MGA") == ["warrior", "--livery=MGA-N0MGA"]
    with pytest.raises(ValueError):
        hangar.fly_args(w, "../../etc")


def test_every_fleet_number_shown_has_a_source():
    for s in hangar.fleet_specs(REPO):
        b = hangar.book(s)
        for k in ("mtow_lb", "vy", "vx", "cruise_ktas", "cruise_gph"):
            v, src = b[k]
            assert v is None or src, (s["key"], k)


def test_plan_aloft_level_missing_fields_gives_plain_message():
    from backend.studios import weather as w
    p = w.default_plan()
    p.update(apply="next", winds="custom", aloft=[{"elevation_ft": 3000}, {"ft": 6000, "dir": 280, "kt": 30}])
    with pytest.raises(ValueError, match="height"):
        w.validate_plan(p)
