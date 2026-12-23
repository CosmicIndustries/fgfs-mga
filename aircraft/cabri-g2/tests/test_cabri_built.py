"""Static checks on the built Cabri G2 overlay (aircraft/cabri-g2/built/R22): run with pytest."""
import os, re, xml.etree.ElementTree as ET
B = os.path.join(os.path.dirname(__file__), "..", "built", "R22")

def rotor(name):
    root = ET.parse(os.path.join(B, "Cabri-G2.xml")).getroot()
    return next(r for r in root.iter("rotor") if r.get("name") == name), root

def test_main_rotor_matches_tcds():
    m, root = rotor("main")
    assert m.get("diameter") == "7.20"
    assert m.get("numblades") == "3"
    assert m.get("rpm") == "530"
    assert m.get("ccw") == "0"                      # clockwise seen from above
    assert root.get("mass") == "945"                # Guimbal empty weight

def test_fenestron_and_pedals():
    t, _ = rotor("tail")
    assert t.get("diameter") == "0.60"
    assert t.get("numblades") == "7"
    assert t.get("ny") == "1"
    assert t.get("y") == "0.0"
    for ci in t.iter("control-input"):
        if "rudder" in ci.get("axis"):
            assert (ci.get("dst0"), ci.get("dst1")) == ("-1.0", "1.0")

def test_power_and_fuel():
    _, root = rotor("main")
    assert root.find("rotorgear").get("max-power-engine") == "145"
    tanks = root.findall("tank")
    assert len(tanks) == 1
    assert tanks[0].get("capacity") == "269"

def test_set_file_includes_r22():
    s = open(os.path.join(B, "Cabri-G2-set.xml")).read()
    assert 'include="R22-set.xml"' in s
    assert "<aero>Cabri-G2</aero>" in s


def test_cabri_weight_limit():
    """The R22's limits.nas warns above /limits/MTOW; the Cabri G2 set gives its own (700 kg = 1,543 lb)."""
    import xml.etree.ElementTree as ET, pathlib
    t = ET.parse(pathlib.Path(__file__).resolve().parents[1] / "built/R22/Cabri-G2-set.xml")
    assert t.find("limits/MTOW").text.strip() == "1543"


def test_cabri_starts_with_hover_cyclic_trim():
    """A joystick centres itself; the Cabri hovers with the cyclic right and aft, so it starts trimmed there."""
    import xml.etree.ElementTree as ET, pathlib
    t = ET.parse(pathlib.Path(__file__).resolve().parents[1] / "built/R22/Cabri-G2-set.xml")
    assert float(t.find("controls/flight/aileron-trim").text) == 0.24     # right: clockwise rotor
    assert float(t.find("controls/flight/elevator-trim").text) == -0.18   # aft
