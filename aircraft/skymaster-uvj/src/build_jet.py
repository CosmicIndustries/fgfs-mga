#!/usr/bin/env python3
"""Build the jet Skymasters (concept): the front engine becomes a turbocharged
TSIO-360 (210 hp held to altitude), the rear engine and propeller are replaced by a small
turbojet whose nozzle is canted 10 deg down so the exhaust plume passes under the
horizontal stabiliser instead of into it.

Usage: build_jet.py CESSNA337_DIR OUT_DIR
Run after build_uvj.py into the same OUT_DIR (it reads OUT_DIR's UVJ files). Writes:
  Cessna337J-set.xml / Cessna337J-JSBSim.xml / Models/Cessna337J.xml        (jet, no joint)
  Cessna337J-UVJ-set.xml / Cessna337J-UVJ-JSBSim.xml / Models/Cessna337J-UVJ.xml (jet + joint)
  Engines/turbojet_1000.xml, Engines/direct.xml, Models/jet-tailpipe.ac/.xml,
  Cessna337J-sound.xml
"""
import math, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_variants   # noqa: E402  (engine files: the turbocharged TSIO-360)

THRUST_LBF = float(os.environ.get("JET_THRUST_LBF", "1000"))
WEIGHT_CHANGE_LB = -225      # IO-360 + prop (~385 lb) out, ~160 lb turbojet + tailpipe in
ENGINE_X, ENGINE_Z = 2.32, 0.29
NOZZLE_X0, NOZZLE_X1, NOZZLE_R = 2.55, 3.05, 0.19
NOZZLE_CANT_DEG = float(os.environ.get("JET_NOZZLE_CANT_DEG", "10"))   # nozzle points this far down
FRONT_ENGINE = "engine_TSIO360_210"
# horizontal stabiliser + elevator, from the stock 3D model (m): x from leading edge to
# trailing edge, z of its lower surface
STAB_X0, STAB_X1, STAB_Z_LOW = 4.66, 5.59, 0.448
PLUME_HALF_ANGLE_DEG = 7.0     # visible jet plume spreads about 6-8 deg (half angle)
# with the joint at 2.2 m, pitching the tail down more than ~3 deg puts the stabiliser
# into the plume (see plume_clearance), so the jet UVJ limits tail-down to this
JET_TAIL_DOWN_LIMIT_DEG = 3

ENGINE = """<?xml version="1.0"?>
<!-- Concept turbojet for the jet Skymaster, %(t)d lbf static (Cosmic Industries concept;
     sized like the small 900-1,100 lbf turbojets used in target drones and light jets). -->
<turbine_engine name="Concept turbojet %(t)d lbf">
  <milthrust unit="LBS"> %(t)d </milthrust>
  <bypassratio> 0.0 </bypassratio>
  <tsfc> 1.05 </tsfc>
  <bleed> 0.02 </bleed>
  <idlen1> 35.0 </idlen1>
  <idlen2> 55.0 </idlen2>
  <maxn1> 100.0 </maxn1>
  <maxn2> 100.0 </maxn2>
  <augmented> 0 </augmented>
  <injected> 0 </injected>
  <function name="IdleThrust">
    <table>
      <independentVar lookup="row">velocities/mach</independentVar>
      <independentVar lookup="column">atmosphere/density-altitude</independentVar>
      <tableData>
               -10000   0       10000   20000
        0.0    0.0600   0.0520  0.0420  0.0320
        0.2    0.0450   0.0400  0.0330  0.0250
        0.4    0.0300   0.0270  0.0220  0.0170
      </tableData>
    </table>
  </function>
  <function name="MilThrust">
    <table>
      <independentVar lookup="row">velocities/mach</independentVar>
      <independentVar lookup="column">atmosphere/density-altitude</independentVar>
      <tableData>
               -10000   0       10000   20000
        0.0    1.1300   1.0000  0.7700  0.5800
        0.2    1.0700   0.9500  0.7400  0.5600
        0.4    1.0800   0.9600  0.7600  0.5800
      </tableData>
    </table>
  </function>
</turbine_engine>
"""

DIRECT = '<?xml version="1.0"?>\n<direct name="Direct thrust"/>\n'

_c = math.radians(NOZZLE_CANT_DEG)
NOZZLE_EXIT_X = NOZZLE_X0 + (NOZZLE_X1 - NOZZLE_X0) * math.cos(_c)
NOZZLE_EXIT_Z = ENGINE_Z - (NOZZLE_X1 - NOZZLE_X0) * math.sin(_c)


def plume_top(x):
    """Height (m) of the plume's upper edge at station x."""
    dx = x - NOZZLE_EXIT_X
    centre = NOZZLE_EXIT_Z - dx * math.tan(_c)
    return centre + (NOZZLE_R * 0.82 + dx * math.tan(math.radians(PLUME_HALF_ANGLE_DEG))) / math.cos(_c)


def plume_clearance(joint_x=None, tail_pitch_deg=0.0, joint_z=0.55):
    """Gap (m) between the plume's upper edge and the stabiliser's lower surface at its
    leading and trailing edges, with the UV-joint tail pitched tail_pitch_deg (+ = tail
    up) about a joint at joint_x. Negative = the plume hits it."""
    out = []
    p = math.radians(tail_pitch_deg)
    for x, z in ((STAB_X0, STAB_Z_LOW), (STAB_X1, STAB_Z_LOW)):
        if joint_x is not None:
            x, z = (joint_x + (x - joint_x) * math.cos(p) - (z - joint_z) * math.sin(p),
                    joint_z + (x - joint_x) * math.sin(p) + (z - joint_z) * math.cos(p))
        out.append(z - plume_top(x))
    return out


JET_ENGINE_BLOCK = """<!-- Trasero: concept turbojet (rear IO-360 and propeller removed) -->
   <engine file="turbojet_1000">
     <location unit="M"> <x>%.3f</x> <y>0</y> <z>%.3f</z> </location>
     <orient unit="DEG"> <pitch>0</pitch> <roll>0</roll> <yaw>0</yaw> </orient>
     <feed>1</feed>
     <thruster file="direct">
       <location unit="M"> <x>%.3f</x> <y>0</y> <z>%.3f</z> </location>
       <!-- nozzle canted %.0f deg down: the thrust line tilts up by the same angle -->
       <orient unit="DEG"> <pitch>%.1f</pitch> <roll>0</roll> <yaw>0</yaw> </orient>
     </thruster>
   </engine>
""" % (ENGINE_X, ENGINE_Z, NOZZLE_EXIT_X, NOZZLE_EXIT_Z, NOZZLE_CANT_DEG, NOZZLE_CANT_DEG)

MASS = """
	<pointmass name="Jet conversion weight change">
		<weight unit="LBS"> %d </weight>
		<location name="POINTMASS" unit="M"> <x>2.45</x> <y>0</y> <z>0.29</z> </location>
	</pointmass>
""" % WEIGHT_CHANGE_LB


def jet_fdm(src, dst, name):
    x = open(src).read()
    x = re.sub(r'<fdm_config name="[^"]*"', '<fdm_config name="%s"' % name, x, 1)
    # the rear engine is the second <engine ...> block in <propulsion>
    starts = [m.start() for m in re.finditer(r'<engine file="engine_IO360C">', x)]
    assert len(starts) == 2, starts
    a = x.rfind("<!--", 0, starts[1])          # keep the comment line with it out
    a = a if x[a:starts[1]].count("\n") <= 1 else starts[1]
    b = x.index("</engine>", starts[1]) + len("</engine>")
    x = x[:a] + JET_ENGINE_BLOCK + x[b:]
    # front engine: turbocharged TSIO-360 (same 210 hp, held to altitude)
    assert x.count('<engine file="engine_IO360C">') == 1
    x = x.replace('<engine file="engine_IO360C">', '<engine file="%s">' % FRONT_ENGINE)
    x = x.replace(" </mass_balance>", MASS + " </mass_balance>", 1)
    assert "Jet conversion" in x
    open(dst, "w").write(x)


def tailpipe_ac(path):
    n = 20
    v = []
    L0 = NOZZLE_X1 - NOZZLE_X0
    for s_ in (0.0, L0):                            # along the canted axis
        r = NOZZLE_R * (1.0 if s_ == 0 else 0.82)
        cx, cz = NOZZLE_X0 + s_ * math.cos(_c), ENGINE_Z - s_ * math.sin(_c)
        for i in range(n):
            a = 2 * math.pi * i / n
            y = r * math.cos(a)
            x, z = cx + r * math.sin(a) * math.sin(_c), cz + r * math.sin(a) * math.cos(_c)
            v.append((x, z, -y))                    # model (x, y, z) -> AC (x, z, -y)
    L = ['AC3Db', 'MATERIAL "Tailpipe" rgb 0.35 0.35 0.37  amb 0.4 0.4 0.4  emis 0 0 0  spec 0.6 0.6 0.6  shi 40  trans 0',
         'MATERIAL "Nozzle" rgb 0.05 0.05 0.05  amb 0.1 0.1 0.1  emis 0 0 0  spec 0.1 0.1 0.1  shi 10  trans 0',
         'OBJECT world', 'kids 1', 'OBJECT poly', 'name "JetTailpipe"', 'numvert %d' % len(v)]
    L += ["%.4f %.4f %.4f" % p for p in v]
    L.append("numsurf %d" % (n + 1))
    for i in range(n):
        j = (i + 1) % n
        L += ["SURF 0x10", "mat 0", "refs 4", "%d 0 0" % i, "%d 0 0" % j, "%d 0 0" % (n + j), "%d 0 0" % (n + i)]
    L += ["SURF 0x10", "mat 1", "refs %d" % n] + ["%d 0 0" % (n + i) for i in range(n)]
    L.append("kids 0")
    open(path, "w").write("\n".join(L) + "\n")


def jet_model(src, dst):
    x = open(src).read()
    props = ["HeliceTRAS_01", "HeliceTRAS_02", "HeliceTRAS_03", "HeliceTRAS_04",
             "GiroHeliceTRAS_01", "GiroHeliceTRAS_02"]
    add = ("\n  <!-- ===== Jet Skymaster (concept): rear propeller removed, tailpipe added ===== -->\n"
           "  <animation>\n    <type>select</type>\n"
           + "".join("    <object-name>%s</object-name>\n" % p for p in props) +
           "    <condition><equals><value>0</value><value>1</value></equals></condition>\n  </animation>\n"
           "  <model>\n    <name>JetTailpipe</name>\n"
           "    <path>Aircraft/Cessna337/Models/jet-tailpipe.ac</path>\n  </model>\n")
    i = x.rindex("</PropertyList>")
    open(dst, "w").write(x[:i] + add + "\n" + x[i:])


def jet_sound(src, dst):
    x = open(src).read()
    fx = """
  <!-- Jet Skymaster: rear turbojet -->
  <jet-turbine>
    <name>rear-turbojet</name>
    <mode>looped</mode>
    <path>Sounds/turbojet_fan.wav</path>
    <condition><greater-than><property>engines/engine[1]/n1</property><value>15</value></greater-than></condition>
    <volume><property>engines/engine[1]/n1</property><factor>0.009</factor><min>0.15</min><max>0.9</max></volume>
    <pitch><property>engines/engine[1]/n1</property><factor>0.012</factor><offset>0.2</offset><min>0.3</min><max>1.5</max></pitch>
    <position><x>2.9</x><y>0</y><z>0.3</z></position>
  </jet-turbine>
"""
    fx = fx.replace("<jet-turbine>", "<engine>").replace("</jet-turbine>", "</engine>")
    i = x.index("<fx>") + len("<fx>")
    open(dst, "w").write(x[:i] + fx + x[i:])


JET_NASAL = """
<nasal>
  <jetstart>
    <script><![CDATA[
      # rear turbojet: start with J (starter 12 s, fuel on once N2 passes 20%)
      globals.jet337_start = func {
        setprop("/controls/engines/engine[1]/cutoff", 1);
        setprop("/controls/engines/engine[1]/starter", 1);
        gui.popupTip("Rear turbojet: starter on");
        var t = maketimer(1, func {
          if ((getprop("/engines/engine[1]/n2") or 0) > 20) {
            setprop("/controls/engines/engine[1]/cutoff", 0);
          }
          if (getprop("/engines/engine[1]/running")) {
            setprop("/controls/engines/engine[1]/starter", 0); t.stop();
            gui.popupTip("Rear turbojet running");
          }
        });
        t.start();
        settimer(func { setprop("/controls/engines/engine[1]/starter", 0); t.stop(); }, 40);
      };
    ]]></script>
  </jetstart>
</nasal>
<input>
  <keyboard>
    <key n="74">
      <name>J</name>
      <desc>Start the rear turbojet</desc>
      <binding><command>nasal</command><script>jet337_start();</script></binding>
    </key>
  </keyboard>
</input>
"""


def jet_set(dst, include, desc, aero, model):
    open(dst, "w").write("""<?xml version="1.0"?>
<!-- %s. Concept by Cosmic Industries LLC: the front engine is a turbocharged TSIO-360, the rear
     engine and propeller are replaced by a %d lbf turbojet with its nozzle canted down under the
     stabiliser. Start the turbojet with J. -->
<PropertyList include="%s">
<sim>
  <description>%s</description>
  <variant-of>Cessna337</variant-of>
  <aero>%s</aero>
  <status>development</status>
  <model>
    <path archive="y">Aircraft/Cessna337/Models/%s</path>
  </model>
  <model n="1">
    <path>Aircraft/Cessna337/Models/%s</path>
  </model>
  <sound>
    <path>Aircraft/Cessna337/Cessna337J-sound.xml</path>
  </sound>
</sim>
%s
</PropertyList>
""" % (desc, THRUST_LBF, include, desc, aero, model, model, JET_NASAL))


def main():
    c337, out = sys.argv[1], sys.argv[2]
    for d in ("Engines", "Models"):
        os.makedirs(os.path.join(out, d), exist_ok=True)
    open(os.path.join(out, "Engines/turbojet_1000.xml"), "w").write(ENGINE % {"t": THRUST_LBF})
    build_variants.engine_files(out)
    le, te = plume_clearance()
    print("jet plume vs stabiliser: %.2f m clear at its leading edge, %.2f m at its trailing edge%s"
          % (le, te, "" if min(le, te) > 0 else "  ** PLUME HITS THE STABILISER **"))
    for jx in (2.20, 4.40):
        row = []
        for tp in (-15, -5, 0, 10, 20):
            g = min(plume_clearance(jx, tp))
            row.append("%+d deg %s" % (tp, ("%.2f m clear" % g) if g > 0 else "HITS (%.2f m)" % g))
        print("  with the UV joint at %.1f m, tail pitched: %s" % (jx, " | ".join(row)))
    open(os.path.join(out, "Engines/direct.xml"), "w").write(DIRECT)
    tailpipe_ac(os.path.join(out, "Models/jet-tailpipe.ac"))
    jet_fdm(os.path.join(c337, "Cessna337-JSBSim.xml"), os.path.join(out, "Cessna337J-JSBSim.xml"), "Cessna 337 jet (concept)")
    jet_fdm(os.path.join(out, "Cessna337-UVJ-JSBSim.xml"), os.path.join(out, "Cessna337J-UVJ-JSBSim.xml"), "Cessna 337 jet UVJ (concept)")
    # jet UVJ: its own copy of the joint system with the tail-down limit that keeps the
    # stabiliser out of the plume
    sysx = open(os.path.join(out, "Systems/uvjoint.xml")).read()
    sysx, n = re.subn(r'<property value="[\d.]+">uvjoint/pitch-down-limit-deg</property>',
                      '<property value="%d">uvjoint/pitch-down-limit-deg</property>' % JET_TAIL_DOWN_LIMIT_DEG, sysx)
    assert n == 1
    sysx = sysx.replace('<system name="uvjoint"', '<system name="uvjoint-jet"', 1)
    open(os.path.join(out, "Systems/uvjoint-jet.xml"), "w").write(
        sysx.replace("<system", "<!-- jet 337: tail-down limited to %d deg so the stabiliser stays out of the turbojet plume -->\n<system"
                     % JET_TAIL_DOWN_LIMIT_DEG, 1))
    p = os.path.join(out, "Cessna337J-UVJ-JSBSim.xml")
    fx = open(p).read()
    assert fx.count('<system file="uvjoint"/>') == 1
    open(p, "w").write(fx.replace('<system file="uvjoint"/>', '<system file="uvjoint-jet"/>'))
    jet_model(os.path.join(c337, "Models/Cessna337.xml"), os.path.join(out, "Models/Cessna337J.xml"))
    jet_model(os.path.join(out, "Models/Cessna337-UVJ.xml"), os.path.join(out, "Models/Cessna337J-UVJ.xml"))
    jet_sound(os.path.join(c337, "Cessna337-sound.xml"), os.path.join(out, "Cessna337J-sound.xml"))
    jet_set(os.path.join(out, "Cessna337J-set.xml"), "Cessna337-set.xml", "Cessna 337 Skymaster jet (concept): turbo TSIO-360 front, 1,000 lbf turbojet rear",
            "Cessna337J-JSBSim", "Cessna337J.xml")
    jet_set(os.path.join(out, "Cessna337J-UVJ-set.xml"), "Cessna337-UVJ-set.xml",
            "Cessna 337 Skymaster jet UVJ (concept): turbo TSIO-360 front, turbojet rear, universal-joint tail booms", "Cessna337J-UVJ-JSBSim", "Cessna337J-UVJ.xml")
    print("jet variants built into", out)


if __name__ == "__main__":
    main()
