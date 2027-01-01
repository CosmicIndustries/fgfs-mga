"""Weather Studio TAFs: the military TAF code (AFMAN 15-124 chapter 1) and what reaches the sim (no Qt).

The manual's own example TAFs are checked against the manual's own reading of them; the real TAFs are
aviationweather.gov's on 2027-01-01 about 0335Z (tests/fixtures), typos included."""
import json
import os
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from backend.studios import taf, weather, store  # noqa: E402

FIX = ROOT / "tests" / "fixtures"
NOW = datetime(2027, 1, 1, 3, 35, tzinfo=timezone.utc)     # when the fixtures were fetched
REAL = {taf.decode_taf(r, NOW)["station"]: r for r in taf.split_reports((FIX / "taf-military-2027-01-01.txt").read_text())}
JSON_ROWS = json.loads((FIX / "taf-json-2027-01-01.json").read_text())


@pytest.fixture(autouse=True)
def homes(tmp_path, monkeypatch):
    monkeypatch.setenv("XDG_CONFIG_HOME", str(tmp_path / "config"))
    monkeypatch.setenv("XDG_CACHE_HOME", str(tmp_path / "cache"))
    return tmp_path


def layers(seg, kind):
    return [(L["code"], L["base_agl_ft"], L["top_agl_ft"]) for L in seg["elems"][kind]]


# ------------------------------------------------------------------------ the manual's own examples

def test_afman_figure_1_3_barksdale_read_as_the_manual_reads_it():
    """AFMAN 15-124 Figure 1.3 and paragraphs 1.3.8.1 to 1.3.8.1.4."""
    d = taf.decode_taf("TAF KBAD 011555Z 0116/0222 03008KT 0800 PRFG FEW000 BKN005 BKN012 QNH3001INS "
                       "TEMPO 0118/0121 14012G18KT 3200 -SHSN BLSN FEW000 OVC006 620065 "
                       "FM012145 15012G20KT 9999 NSW OVC030 QNH2992INS "
                       "BECMG 0123/0124 15012G20KT 3200 -SN BLSN FEW000 OVC004 620046 QNH2983INS "
                       "TEMPO 0201/0203 13015G25KT 0200 -FZDZ FG VV001 660001 650109 TX00/0121Z TNM01/0212Z",
                       datetime(2027, 1, 1, 16, 0, tzinfo=timezone.utc))
    assert d["problems"] == [] and d["unknown"] == [] and d["military"]
    base, t1, fm, becmg, t2 = d["segments"]
    assert base["elems"]["vis"]["m"] == 800 and base["elems"]["qnh_inhg"] == 30.01
    # "light rime icing from 600 to 5600 feet above ground level"
    assert layers(t1, "icing") == [("2", 600, 5600)] and t1["elems"]["icing"][0]["text"] == "light icing in cloud (rime)"
    assert fm["nsw"] and fm["elems"]["qnh_inhg"] == 29.92 and fm["elems"]["vis"]["m"] == 9999
    # "light rime icing from 400 to 6400 feet AGL and the lowest altimeter setting ... 29.83"
    assert layers(becmg, "icing") == [("2", 400, 6400)] and becmg["elems"]["qnh_inhg"] == 29.83
    # "moderate icing (clear) in precipitation from surface to 1000 feet AGL and moderate icing in cloud (rime)
    # from 1000 feet AGL up to 10000 feet AGL"
    assert layers(t2, "icing") == [("6", 0, 1000), ("5", 1000, 10000)]
    assert t2["elems"]["vis"]["m"] == 200
    # "maximum temperature is 00°C at 012100Z ... minimum temperature is minus 01°C at 021200Z"
    assert d["tx"]["c"] == 0 and d["tx"]["at"].startswith("2027-01-01T21:00")
    assert d["tn"]["c"] == -1 and d["tn"]["at"].startswith("2027-01-02T12:00")


def test_afman_figure_1_4_ramstein_correction():
    """Figure 1.4: light rime icing in cloud 1500 to 9500 ft, occasional moderate turbulence in cloud surface
    to 9000 ft, lowest altimeter 29.60 then 29.65, TX15 TN04."""
    d = taf.decode_taf("TAF COR ETAR 011615Z 0116/0222 28012G25KT 8000 -RASN SCT006 BKN015 OVC020 620158 540009 "
                       "QNH2960INS BECMG 0118/0119 27012KT 9999 NSW SCT015 BKN020 QNH2965INS TX15/0120Z TN04/0211Z",
                       datetime(2027, 1, 1, 16, 30, tzinfo=timezone.utc))
    assert d["modifier"] == "COR" and d["problems"] == [] and d["unknown"] == []
    base, becmg = d["segments"]
    assert layers(base, "icing") == [("2", 1500, 9500)]
    assert layers(base, "turbulence") == [("4", 0, 9000)]
    assert base["elems"]["turbulence"][0]["text"] == "occasional moderate turbulence in cloud"
    assert base["elems"]["turbulence"][0]["fg_magnitude"] == pytest.approx(2 / 3, abs=1e-3)
    assert (base["elems"]["qnh_inhg"], becmg["elems"]["qnh_inhg"]) == (29.60, 29.65)
    assert (d["tx"]["c"], d["tn"]["c"]) == (15, 4)


def test_afman_figure_1_7_low_level_wind_shear():
    d = taf.decode_taf("TAF KXYZ 011555Z 0116/0222 03008KT 0800 PRFG FEW000 BKN005 BKN012 WS015/12038KT QNH3001INS",
                       datetime(2027, 1, 1, 16, 0, tzinfo=timezone.utc))
    assert d["segments"][0]["elems"]["wind_shear"] == {"height_agl_ft": 1500, "dir": 120, "kt": 38}
    assert any("wind shear at 1,500 ft" in x for x in taf.segment_lines(d)[0]["extras"])


def test_every_table_code_is_covered():
    assert sorted(taf.ICING) == [str(i) for i in range(10)]                    # Table 1.5
    assert sorted(taf.TURBULENCE) == [str(i) for i in range(10)] + ["X"]       # Table 1.7
    assert taf.FG_TURB == {"none": 0.0, "light": 1 / 3, "moderate": 2 / 3, "severe": 1.0, "extreme": 1.0}
    d = taf.decode_taf("TAF KXYZ 011555Z 0116/0222 00000KT 9999 SKC 5X0102 QNH2992INS", NOW)
    L = d["segments"][0]["elems"]["turbulence"][0]
    assert (L["text"], L["level"], L["base_agl_ft"], L["top_agl_ft"]) == ("extreme turbulence", "extreme", 1000, 3000)


# ------------------------------------------------------------------------ real TAFs, Jan 1 2027

def test_every_real_taf_decodes():
    assert len(REAL) == 13
    for st, raw in REAL.items():
        d = taf.decode_taf(raw, NOW)
        assert d["military"], st
        assert d["unknown"] == ([] if st != "KNPA" else ["FN20033"]), st
        assert d["valid_from"] and d["valid_to"] and d["segments"], st


def test_barksdale_typos_are_named_not_guessed():
    d = taf.decode_taf(REAL["KBAD"], NOW)
    p = d["problems"]
    assert len(p) == 4
    assert p[0].startswith("BECMG 2916/1017 ends on Jan 10 at 1700Z, outside the TAF's valid period")
    assert p[1] == "QNH3024NS: the manual writes QNH3024INS; read as 30.24 inches of mercury"
    assert "TX15/2821Z is outside" in p[2] and "TN02/2901Z is outside" in p[3]
    assert d["next_taf"].startswith("2027-01-05T12:00") and d["no_amendments_after"].startswith("2026-12-29T11:00")
    assert any("next TAF Jan 5 at 1200Z" in x for x in taf.military_summary(d, NOW))


def test_missing_issue_time_and_odd_remarks():
    d = taf.decode_taf(REAL["KNPA"], NOW)
    assert "no issue time (YYGGggZ) after the station" in d["problems"]
    assert any("without a Z" in x for x in d["problems"])
    assert d["issued"] is None and d["hours"] == 24
    kinds = [r["kind"] for r in d["remarks"]]
    assert kinds.count("last") == 1 and kinds.count("metwatch") == 1


def test_ramstein_live_hazards_and_trend():
    d = taf.decode_taf(REAL["ETAR"], NOW)
    base = d["segments"][0]
    assert layers(base, "icing") == [("2", 2000, 6000)] and layers(base, "turbulence") == [("2", 0, 5000)]
    s = taf.military_summary(d, NOW)
    assert s[0] == "Pressure falling: lowest altimeter 29.57 inHg at the start, 29.33 at the end (28.88 to 29.90 on the way)"
    assert "Now: Occasional moderate turbulence in clear air from the surface to 5,000 ft above the field" in s


def test_frost_note_only_at_or_below_freezing():
    dov = taf.military_summary(taf.decode_taf(REAL["KDOV"], NOW), NOW)
    grk = taf.military_summary(taf.decode_taf(REAL["KGRK"], NOW), NOW)
    assert any(x.startswith("Coldest -2°C") and "frost" in x for x in dov)
    assert not any("frost" in x for x in grk)


def test_civilian_tafs_are_not_military():
    for r in taf.split_reports((FIX / "taf-bbox-kezm-2027-01-01.txt").read_text()):
        d = taf.decode_taf(r, NOW)
        assert d["military"] == (d["station"] in ("KLSF", "KVAD")), d["station"]
        assert d["problems"] == [] and d["unknown"] == [], d["station"]


def test_prevailing_applies_becmg_after_it_ends_and_keeps_tempo_apart():
    d = taf.decode_taf(REAL["ETAR"], NOW)
    p = taf.prevailing(d, datetime(2027, 1, 1, 3, 35, tzinfo=timezone.utc))
    assert p["elems"]["qnh_inhg"] == 29.57 and p["tempo"] == []
    p = taf.prevailing(d, datetime(2027, 1, 1, 4, 30, tzinfo=timezone.utc))       # BECMG 0103/0104 done, TEMPO on
    assert p["elems"]["qnh_inhg"] == 29.34 and [t["group"] for t in p["tempo"]] == ["TEMPO 0104/0106"]
    assert [(L["code"], L["top_agl_ft"]) for L in p["elems"]["turbulence"]] == [("1", 5000)]
    assert taf.prevailing(d, datetime(2027, 1, 2, 9, 0, tzinfo=timezone.utc))["note"] == "the TAF has run out"


def test_sim_turbulence_uses_flightgears_scale_and_leaves_tempo_out():
    d = taf.decode_taf(REAL["ETAR"], NOW)
    now = taf.sim_turbulence(d, NOW)
    assert now == [{"base_agl_ft": 0, "top_agl_ft": 5000, "magnitude": pytest.approx(0.667), "text":
                    "occasional moderate turbulence in clear air"}]
    later = taf.sim_turbulence(d, datetime(2027, 1, 1, 4, 30, tzinfo=timezone.utc))
    assert [(L["magnitude"], L["text"]) for L in later] == [(pytest.approx(0.333), "light turbulence")]
    assert taf.sim_turbulence(d, datetime(2027, 1, 3, tzinfo=timezone.utc)) == []
    assert taf.sim_turbulence(taf.decode_taf(REAL["KWRB"], NOW), datetime(2026, 12, 31, 0, tzinfo=timezone.utc)) == []


# ------------------------------------------------------------------------ fetching and the launch

def _json_fetch(rows, status=200):
    def f(url):
        return status, json.dumps(rows)
    return f


def test_military_tafs_near_kezm_nearest_first():
    r = weather.fetch_tafs_near(32.2142, -82.9958, 150.0, fetch=_json_fetch(JSON_ROWS), now=NOW)
    ids = [(t["id"], t["military"]) for t in r["tafs"]]
    # distances checked with an independent haversine: KMCN 43.8, KABY 73.5, KVAD 74.8, KSVN 95.6, KLSF 101.1,
    # KNBC 116.4, KMGE 128.1, then KHRT 217.7 (outside 150 nm)
    assert r["live"] and ids == [("KVAD", True), ("KSVN", True), ("KLSF", True), ("KNBC", True), ("KMGE", True),
                                 ("KMCN", False), ("KABY", False)]
    vad = r["tafs"][0]
    assert vad["nm"] == 75 and vad["elev_ft"] == 230 and vad["summary"] and vad["lines"][0].startswith("TAF AMD KVAD")
    off = weather.fetch_tafs_near(32.2142, -82.9958, 150.0, offline=True, now=NOW)
    assert [t["id"] for t in off["tafs"]] == [t["id"] for t in r["tafs"]] and not off["live"]


def test_taf_sim_args_for_flightgear():
    rows = [r for r in JSON_ROWS if r["icaoId"] == "ETAR"]
    args, note = weather.taf_sim_args("ETAR", now=NOW, fetch=_json_fetch(rows))
    assert "--prop:int:/environment/mga-taf/layer-count=1" in args
    assert "--prop:double:/environment/mga-taf/elev-ft=758" in args
    assert "--prop:double:/environment/mga-taf/layer[0]/top-agl-ft=5000" in args
    assert "--prop:double:/environment/mga-taf/layer[0]/magnitude-norm=0.667" in args
    assert note.startswith("ETAR's TAF turbulence (live): Occasional moderate turbulence in clear air")
    # saved copy when the network is down, none when the TAF has run out, none for a TAF without 5-groups
    args2, note2 = weather.taf_sim_args("ETAR", now=NOW, fetch=lambda u: (0, "not reached"))
    assert args2 == args and "saved copy" in note2
    assert weather.taf_sim_args("ETAR", now=datetime(2027, 1, 3, tzinfo=timezone.utc), offline=True)[0] == []
    mcn = [r for r in JSON_ROWS if r["icaoId"] == "KMCN"]
    a, n = weather.taf_sim_args("KMCN", now=NOW, fetch=_json_fetch(mcn))
    assert a == [] and n == "KMCN's TAF (live): no turbulence layers forecast now"


def test_plan_keeps_the_taf_station_and_studio_args_says_so():
    p = weather.save_plan({"apply": "always", "weather": "live", "winds": "noaa", "taf_turbulence": True,
                           "taf_station": "etar"})
    assert p["taf_turbulence"] and p["taf_station"] == "ETAR"
    with pytest.raises(ValueError):
        weather.validate_plan(dict(p, taf_station="rm -rf"))
    r = subprocess.run([sys.executable, str(ROOT / "tools" / "studio_args.py"), "weather", "--peek"],
                       capture_output=True, text=True, env=dict(os.environ))
    assert r.returncode == 0 and r.stdout.splitlines() == ["# ETAR's TAF turbulence: read at launch"]
    off = weather.save_plan({"apply": "always", "weather": "live", "winds": "noaa"})
    assert off["taf_turbulence"] is False
