"""Rules of the avionics round 2 trainers (no Qt needed for these)."""
from backend import avionics_trainer as av


def test_nxi_layout_softkeys_follow_map_hsi_layout_path():
    s = dict(av.DEFAULT_NXI_STATE)
    assert "MAP/HSI" in av.nxi_softkeys(s) and "INSET" not in av.nxi_softkeys(s)
    s = av.nxi_press(s, "MAP/HSI")
    assert av.nxi_softkeys(s)[1] == "LAYOUT"
    s = av.nxi_press(s, "LAYOUT")
    s = av.nxi_press(s, "INSET MAP")
    assert s["layout"] == "INSET"
    s = av.nxi_press(s, "HSI MAP")
    assert s["layout"] == "HSI"          # inset and HSI map never on together
    s = av.nxi_press(s, "MAP OFF")
    assert s["layout"] == "OFF"
    s = av.nxi_press(s, "BACK")
    s = av.nxi_press(s, "BACK")
    assert s["softkey_level"] == "TOP"
    s = av.nxi_press(s, "HSI MAP")       # not on this level: no change
    assert s["layout"] == "OFF"


def test_nxi_range_is_half_to_thirty_nm():
    s = dict(av.DEFAULT_NXI_STATE)
    for _ in range(30):
        s = av.nxi_turn_range(s, -1)
    assert av.nxi_range_nm(s) == 0.5
    for _ in range(30):
        s = av.nxi_turn_range(s, 1)
    assert av.nxi_range_nm(s) == 30.0


def test_nxi_runway_calls_pick_smallest_mark_at_or_above_distance_left():
    s = dict(av.DEFAULT_NXI_STATE)
    for left, call in ((5000, ""), (3000, "3000"), (2600, "3000"), (1900, "2000"),
                       (999, "1000"), (450, "500"), (0, "500")):
        s = av.nxi_set_roll(s, True, left)
        assert s["callout"] == (f"{call} FT REMAINING" if call else ""), left
    assert s["callouts_given"] == [3000, 2000, 1000, 500]
    s = av.nxi_set_roll(s, False, 0)
    assert s["callout"] == "" and s["callouts_given"] == []


def test_nxi_com_station_name_and_band():
    s = dict(av.DEFAULT_NXI_STATE)
    assert av.nxi_station(s["com_active"]) == "KEZM TWR"
    s = av.nxi_flip_com(s)
    assert av.nxi_station(s["com_active"]) == "KEZM GND"
    s = av.nxi_set_com_standby(s, "140.0")
    assert s["com_standby"] == "124.550" and "118.000" in s["message"]
    s = av.nxi_set_com_standby(s, "122.8")
    assert s["com_standby"] == "122.800" and av.nxi_station("122.800") == ""


def test_gtn_keypad_swap_direct_leg_nearest_cdi_model():
    s = dict(av.DEFAULT_GTN_STATE)
    s = av.gtn_press(s, "STBY-NAV")
    for k in "109.9":
        s = av.gtn_press(s, k)
    s = av.gtn_press(s, "ENTER")
    assert s["nav_standby"] == "109.90" and s["page"] == "HOME"
    s = av.gtn_press(s, "STBY-COM")
    for k in "140.00":
        s = av.gtn_press(s, k)
    s = av.gtn_press(s, "ENTER")
    assert s["com_standby"] == "121.175" and s["message"].startswith("COM 118")
    s = av.gtn_press(s, "SWAP-NAV")
    assert s["nav_active"] == "109.90"
    s = av.gtn_press(s, "DIRECT")
    s = av.gtn_set_direct_entry(s, "xx9")
    s = av.gtn_press(s, "ACTIVATE")
    assert s["message"] == "WAYPOINT NOT FOUND" and not s["direct_to"]
    s = av.gtn_set_direct_entry(s, "ksav")
    s = av.gtn_press(s, "ACTIVATE")
    assert av.gtn_active_waypoint(s) == "KSAV"
    s = av.gtn_press(s, "LEG:1")
    assert s["direct_to"] == "" and av.gtn_active_waypoint(s) == "KMCN"
    near = av.gtn_nearest(s)
    assert near[0]["ident"] == "KEZM" and all(a["distance"] <= b["distance"] for a, b in zip(near, near[1:]))
    s = av.gtn_press(s, "NRST:KEZM")
    assert s["direct_to"] == "KEZM" and s["page"] == "MAP"
    s = av.gtn_press(s, "CDI")
    assert s["cdi_source"] == "VLOC"
    s = av.gtn_press(s, "MODEL")
    assert s["model"] == "650"
    for _ in range(10):
        s = av.gtn_press(s, "RANGE+")
    assert av.gtn_range_nm(s) == 80


def test_lightbar_matches_the_add_on():
    s = dict(av.DEFAULT_LIGHTBAR_STATE)
    s = av.lightbar_action(s, "NEXT")
    assert s["message"] == "MARK A AND B FIRST"
    s = av.lightbar_action(s, "AB")
    assert s["a_marked"] and not s["b_marked"]
    s = av.lightbar_action(s, "AB")
    assert s["b_marked"] and s["swath"] == 1
    s = av.lightbar_set_xtk(s, 0.4)
    assert av.lightbar_xtk_text(s) == "ON LINE" and av.lightbar_lit_led(s) == 12
    s = av.lightbar_set_xtk(s, 8.0)           # + = steer right, lights to the right (1.6 ft per light)
    assert av.lightbar_xtk_text(s) == "R   8 FT" and av.lightbar_lit_led(s) == 17
    s = av.lightbar_set_xtk(s, -100.0)
    assert av.lightbar_lit_led(s) == 0
    s = av.lightbar_action(s, "NEXT")
    assert s["swath"] == 2 and s["xtk_ft"] == 65
    for _ in range(40):
        s = av.lightbar_action(s, "W-")
    assert s["swath_width_ft"] == 10
    s = av.lightbar_action(s, "CLEAR")
    assert not s["a_marked"] and s["swath_width_ft"] == 10
