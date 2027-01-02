#!/usr/bin/env python3
"""patch_warrior.py on a small stand-in for the FGAddon PA28 (only the parts it edits): install, run twice,
check, undo back to the same bytes, and refusal of a source it doesn't recognise.
  python3 -m pytest -q aircraft/warrior-cockpit/tests/test_patch_warrior.py"""
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest
import xml.dom.minidom

HERE = pathlib.Path(__file__).resolve().parent
TOOL = HERE.parent / "patch_warrior.py"

FIX = {
    "PA28-main.xml": """<?xml version="1.0"?>
<PropertyList>
	<sim><menubar><default>
				<menu n="102">
					<label>Utilities</label>
					<enabled type="bool">true</enabled>
				</menu>
	</default></menubar></sim>
	<nasal>
		<libraries><file>Aircraft/PA28/Nasal/libraries.nas</file></libraries>
	</nasal>
</PropertyList>
""",
    "Nasal/crash-stress.nas": """# Crash and Stress
var damagedHappened = 0;
var messages = { "nose" : "Your nose was damaged!", };

var damage_message = func ( part ) {
	screen.log.write( messages[part] );
}\t\t

var crashStress = {
	reset: func() {
		if (damagedHappened) {
			damagedHappened = 0;
		}
	},
};
""",
    "Systems/pa28-ground-reactions.xml": """<?xml version="1.0"?>
<ground_reactions>
	<contact type="BOGEY" name="NOSE">
		<location unit="M"><x>-2.5864</x><y>0</y><z>-1.26345</z></location>
		<static_friction>0.7</static_friction> <!-- Helps nose wheel steering - no effect on braking -->
		<spring_coeff unit="LBS/FT">1900</spring_coeff>
		<damping_coeff unit="LBS/FT/SEC">1000</damping_coeff>
		<damping_coeff_rebound unit="LBS/FT/SEC">10</damping_coeff_rebound>
		<max_steer unit="DEG">30</max_steer>
		<retractable>1</retractable>
	</contact>
	<contact type="BOGEY" name="LEFT_MAIN">
		<location unit="M"><x>-0.70604</x><y>-1.51374</y><z>-1.25738</z></location>
		<spring_coeff unit="LBS/FT">2850</spring_coeff>
		<damping_coeff unit="LBS/FT/SEC">1500</damping_coeff>
		<damping_coeff_rebound unit="LBS/FT/SEC">10</damping_coeff_rebound>
		<retractable>1</retractable>
	</contact>
	<contact type="BOGEY" name="RIGHT_MAIN">
		<location unit="M"><x>-0.70604</x><y>1.51374</y><z>-1.25738</z></location>
		<spring_coeff unit="LBS/FT">2850</spring_coeff>
		<damping_coeff unit="LBS/FT/SEC">1500</damping_coeff>
		<damping_coeff_rebound unit="LBS/FT/SEC">10</damping_coeff_rebound>
		<retractable>1</retractable>
	</contact>
	<contact type="STRUCTURE" name="NOSE_1">
		<location unit="M"><x>-3.14027</x><y>0</y><z>0.12269</z></location>
		<spring_coeff unit="LBS/FT">2000</spring_coeff>
		<damping_coeff unit="LBS/FT/SEC">1000</damping_coeff>
	</contact>
</ground_reactions>
""",
    "PA28-161-160.xml": """<?xml version="1.0"?>
<fdm_config name="IDG-PA28" version="2.0" release="BETA">
	<ground_reactions file="Systems/pa28-ground-reactions"/>
	<system file="pa28-libraries"/>
	<system file="pa28-crash-stress"/>
	<system file="pa28-fcs"/>
</fdm_config>
""",
    "PA28-161-180.xml": """<?xml version="1.0"?>
<fdm_config name="IDG-PA28" version="2.0" release="BETA">
	<ground_reactions file="Systems/pa28-ground-reactions"/>
	<system file="pa28-crash-stress"/>
</fdm_config>
""",
    "Systems/pa28-fcs.xml": """<?xml version="1.0"?>
<system name="PA28: FCS">
	<channel name="Control Inputs">
		<lag_filter name="fcs/aileron-yoke">
			<input>/controls/flight/aileron</input>
			<c1>20</c1>
		</lag_filter>
		<lag_filter name="fcs/elevator-yoke">
			<input>/controls/flight/elevator</input>
			<c1>20</c1>
		</lag_filter>
	</channel>
	<channel name="Brakes">
		<summer name="fcs/left-brake-summer">
			<input>fcs/left-brake-pedal</input>
		</summer>
		<summer name="fcs/right-brake-summer">
			<input>fcs/right-brake-pedal</input>
		</summer>
	</channel>
</system>
""",
    "Sounds/sound.xml": """<?xml version="1.0"?>
<PropertyList><fx>
		<stall-warning>
			<name>stall warning</name>
			<path>stall.wav</path>
			<condition>
				<and>
					<greater-than><property>/fdm/jsbsim/aero/alpha-deg</property><value>6.3</value></greater-than>
				</and>
			</condition>
		</stall-warning>
</fx></PropertyList>
""",
    "Models/Effects/Glass/interior_glass_front.eff": """<?xml version="1.0"?>
<PropertyList><name>interior-glass</name><parameters>
		<frost-level>0</frost-level>
		<fog-level>0</fog-level>
</parameters></PropertyList>
""",
    "Models/Effects/Glass/interior_glass.eff": """<?xml version="1.0"?>
<PropertyList><name>interior-glass</name><parameters>
		<frost-level>0</frost-level>
		<fog-level>0</fog-level>
</parameters></PropertyList>
""",
    "Models/PA28-161-160.xml": """<?xml version="1.0"?>
<PropertyList>
	<animation>
		<type>pick</type>
		<object-name>carbheat.lever</object-name>
		<action><button>0</button><binding><command>property-toggle</command>
			<property>controls/anti-ice/engine[0]/carb-heat-cmd</property></binding></action>
	</animation>
	<!--animation>
		<type>pick</type>
		<object-name>DoorLatch</object-name>
	</animation-->
	<!-- Panel texture -->
	<animation>
		<type>material</type>
		<object-name>panel.main</object-name>
		<texture-prop>options/panel-texture-path</texture-prop>
		<texture>panel-white.png</texture>
	</animation>
	
	<!-- Define Parts for Crash and Stress -->
</PropertyList>
""",
    "Systems/libraries.xml": """<?xml version="1.0"?>
<PropertyList>
	<filter>
		<name>RGB Red Factor combined</name>
		<type>gain</type>
		<input>
			<expression>
				<sum>
					<property>/controls/lighting/panel-norm</property>
				</sum>
			</expression>
		</input>
		<gain>0.1</gain>
		<output>
			<property>/sim/model/pa28/lighting/rgb-ra-r-factor</property>
		</output>
	</filter>
	<filter>
		<name>RGB Green Factor combined</name>
		<type>gain</type>
		<input>
			<expression>
				<sum>
					<property>/controls/lighting/panel-norm</property>
				</sum>
			</expression>
		</input>
		<gain>0.1</gain>
		<output>
			<property>/sim/model/pa28/lighting/rgb-ra-g-factor</property>
		</output>
	</filter>
	<filter>
		<name>RGB Blue Factor combined</name>
		<type>gain</type>
		<input>
			<expression>
				<sum>
					<property>/controls/lighting/panel-norm</property>
				</sum>
			</expression>
		</input>
		<gain>0.1</gain>
		<output>
			<property>/sim/model/pa28/lighting/rgb-ra-b-factor</property>
		</output>
	</filter>
</PropertyList>
""",
    "Models/circuitbreakers.xml": """<?xml version="1.0"?>
<PropertyList>
	<!-- example: <animation><type>translate</type></animation> -->
	<animation>
		<type>pick</type>
		<object-name>cb.fuelpump</object-name>
		<action><button>0</button>
			<binding> <!-- No toggle -->
				<command>property-assign</command>
				<property>controls/electrical/circuit-breakers/fuel-pump</property>
				<value>0</value>
			</binding>
		</action>
	</animation>
</PropertyList>
""",
}


def make(d):
    for rel, text in FIX.items():
        p = pathlib.Path(d, rel)
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)


def snapshot(d):
    out = {}
    for root, _, files in os.walk(d):
        for f in files:
            p = os.path.join(root, f)
            out[os.path.relpath(p, d)] = pathlib.Path(p).read_bytes()
    return out


def run(*args):
    return subprocess.run([sys.executable, "-I", str(TOOL), *args], capture_output=True, text=True)


class PatchWarriorTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.ac = os.path.join(self.tmp.name, "PA28")
        self.bk = os.path.join(self.tmp.name, "backups")
        make(self.ac)
        self.before = snapshot(self.ac)

    def tearDown(self):
        self.tmp.cleanup()

    def test_install_twice_check_undo(self):
        r = run("install", self.ac, "--backups", self.bk)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        for rel in FIX:
            if rel.endswith((".xml", ".eff")):
                xml.dom.minidom.parse(os.path.join(self.ac, rel))           # still well formed
        main = pathlib.Path(self.ac, "PA28-main.xml").read_text()
        self.assertIn("Aircraft/PA28/Nasal/mga-cockpit.nas", main)
        self.assertIn("Walkaround and cabin", main)
        fcs = pathlib.Path(self.ac, "Systems/pa28-fcs.xml").read_text()
        self.assertIn("<input>fcs/mga-elevator-in</input>", fcs)
        self.assertIn('<property value="0">/controls/mga/wheel-hold</property>', fcs)
        self.assertEqual(fcs.count("<input>/controls/mga/wheel-hold</input>"), 2)
        snd = pathlib.Path(self.ac, "Sounds/sound.xml").read_text()
        self.assertIn("/controls/mga/stall-vane-test", snd)
        front = pathlib.Path(self.ac, "Models/Effects/Glass/interior_glass_front.eff").read_text()
        self.assertIn("/sim/mga-cockpit/glass/front-frost", front)
        model = pathlib.Path(self.ac, "Models/PA28-161-160.xml").read_text()
        self.assertIn("Carburetor heat (pull for ON)", model)
        self.assertNotIn("DoorLatch</object-name>\n\t\t<hovered>", model)  # commented-out animation untouched
        self.assertEqual(model.count("<factor-prop>sim/mga-cockpit/daylight-fill</factor-prop>"), 2)  # finish + quadrant
        self.assertIn("<texture>panel-white.png</texture>\n\t\t<emission>", model)
        self.assertIn("<object-name>panel.quadrant</object-name>", model)
        self.assertIn("Aircraft/PA28/Models/mga-cabin/elwire.xml", model)
        lib = pathlib.Path(self.ac, "Systems/libraries.xml").read_text()
        self.assertEqual(lib.count("<property>/sim/mga-cockpit/maplight-norm</property>"), 3)
        self.assertTrue(pathlib.Path(self.ac, "Models/mga-cabin/elwire.ac").is_file())
        cb = pathlib.Path(self.ac, "Models/circuitbreakers.xml").read_text()
        self.assertIn("Circuit breaker: fuel pump", cb)                     # comment inside the pick kept
        self.assertIn("<!-- No toggle -->", cb)
        cs = pathlib.Path(self.ac, "Nasal/crash-stress.nas").read_text()
        self.assertIn("if (contains(shown, part)) return;", cs)
        self.assertIn("\treset: func() {\n\t\tshown = {};\n", cs)
        gr = pathlib.Path(self.ac, "Systems/pa28-ground-reactions.xml").read_text()
        self.assertEqual(gr.count("<strut_force>"), 3)                      # nose and both mains, not structure
        self.assertNotIn("<spring_coeff unit=\"LBS/FT\">1900</spring_coeff>", gr)
        self.assertIn("<value>1900</value><property>gear/unit[0]/compression-ft</property>", gr)
        self.assertIn("<value>10</value><property>gear/unit[2]/compression-velocity-fps</property>", gr)
        self.assertIn("<spring_coeff unit=\"LBS/FT\">2000</spring_coeff>", gr)   # structure point unchanged
        for f in ("PA28-161-160.xml", "PA28-161-180.xml"):
            self.assertEqual(pathlib.Path(self.ac, f).read_text().count('<system file="mga-gear-limits"/>'), 1)
        xml.dom.minidom.parse(os.path.join(self.ac, "Systems/mga-gear-limits.xml"))
        self.assertTrue(pathlib.Path(self.ac, "Nasal/mga-cockpit.nas").is_file())
        self.assertTrue(pathlib.Path(self.ac, "Models/mga-ramp/chocks.ac").is_file())
        after = snapshot(self.ac)
        r = run("install", self.ac, "--backups", self.bk)
        self.assertIn("nothing changed", r.stdout)
        self.assertEqual(snapshot(self.ac), after)
        self.assertEqual(run("check", self.ac).returncode, 0)
        r = run("undo", self.ac, "--backups", self.bk)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(snapshot(self.ac), self.before)
        self.assertFalse(pathlib.Path(self.ac, "Models/mga-ramp").exists())
        self.assertFalse(pathlib.Path(self.ac, "Systems/mga-gear-limits.xml").exists())

    def test_unknown_source_changes_nothing(self):
        p = pathlib.Path(self.ac, "Systems/pa28-fcs.xml")
        p.write_text(p.read_text().replace("<input>/controls/flight/elevator</input>", "<input>x</input>"))
        before = snapshot(self.ac)
        r = run("install", self.ac, "--backups", self.bk)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("nothing changed", r.stderr)
        self.assertEqual(snapshot(self.ac), before)


if __name__ == "__main__":
    unittest.main()
