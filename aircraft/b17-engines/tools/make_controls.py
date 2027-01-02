#!/usr/bin/env python3
"""Write files/Models/mga-engine-controls/ (the B-17's engine controls on the FGAddon pedestal) and
files/Dialogs/mga-b17-engines.xml (the Engines window). fgfs-mga, GPL-2.0-or-later.

  python3 -I make_controls.py        (from anywhere; writes into ../files)

The FGAddon B-17's pedestal (Models/Interior/Panel/Pedestal/pedestal.ac), 0.33 m fore-aft (x -0.13 front to
0.202 aft) and 0.28 m wide (y -0.14 to 0.14): a ridge 0.541 m high at x -0.023, a desk sloping down toward the
pilots to 0.381 m at x 0.123 with the cowl flap knobs on its upper part (x -0.02 to 0.06), and a rounded hump at
the aft end (x 0.139 to 0.2, top about 0.52 m). These parts are placed on it in its own frame (FlightGear model axes: x aft, y right, z up). The layout is
the B-17's in kind (throttles for the pilot's right hand, propeller and mixture controls, one turbo boost dial,
four feathering buttons), not a measured copy of the real quadrant.
"""
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "files", "Models", "mga-engine-controls")
DLG = os.path.join(HERE, "..", "files", "Dialogs", "mga-b17-engines.xml")
YS = [-0.075, -0.025, 0.025, 0.075]      # engines 1..4, left to right
TOP = 0.541

MATS = [("black", (0.06, 0.06, 0.06)), ("grey", (0.30, 0.30, 0.32)), ("red", (0.70, 0.05, 0.04)),
        ("white", (0.85, 0.85, 0.80)), ("alu", (0.62, 0.62, 0.64))]
MI = {n: i for i, (n, _) in enumerate(MATS)}


def ac_pt(p):
    """FlightGear model axes (x aft, y right, z up) -> AC3D (x, y up, z = -y)."""
    x, y, z = p
    return (x, z, -y)


class Obj:
    def __init__(self, name, mat):
        self.name, self.mat, self.v, self.f = name, MI[mat], [], []

    def box(self, c, s):
        (cx, cy, cz), (sx, sy, sz) = c, s
        b = len(self.v)
        for dx in (-1, 1):
            for dy in (-1, 1):
                for dz in (-1, 1):
                    self.v.append((cx + dx * sx / 2, cy + dy * sy / 2, cz + dz * sz / 2))
        # faces by corner index bits (dx, dy, dz) -> 4*ix + 2*iy + iz; outward winding
        for q in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self.f.append([b + k for k in q])
        return self

    def cyl(self, c, axis, r, length, n=16):
        """Cylinder along axis 'x' or 'z' centred at c (z is x's frame turned by a cyclic swap of the axes,
        a proper rotation, so the faces keep their outward winding)."""
        cx, cy, cz = c
        b = len(self.v)
        for end in (-1, 1):
            for k in range(n):
                a = 2 * math.pi * k / n
                e = (end * length / 2, r * math.cos(a), r * math.sin(a))
                if axis == "z":
                    e = (e[1], e[2], e[0])
                elif axis == "y":
                    e = (e[2], e[0], e[1])
                elif not isinstance(axis, str):   # a unit vector in the x-z plane: turn x onto it about y
                    ax, _, az = axis
                    e = (e[0] * ax - e[2] * az, e[1], e[0] * az + e[2] * ax)
                self.v.append((cx + e[0], cy + e[1], cz + e[2]))
        for k in range(n):
            k2 = (k + 1) % n
            self.f.append([b + k, b + k2, b + n + k2, b + n + k])
        self.f.append([b + k for k in range(n)][::-1])
        self.f.append([b + n + k for k in range(n)])
        return self

    def ac(self):
        s = "OBJECT poly\nname \"%s\"\nnumvert %d\n" % (self.name, len(self.v))
        s += "".join("%.5f %.5f %.5f\n" % ac_pt(p) for p in self.v)
        s += "numsurf %d\n" % len(self.f)
        for face in self.f:
            s += "SURF 0x10\nmat %d\nrefs %d\n" % (self.mat, len(face))
            s += "".join("%d 0 0\n" % k for k in face)
        return s + "kids 0\n"


def desk_z(x):
    """Height of the pedestal's sloped desk (it falls from the ridge at x -0.023, 0.541 m, to 0.381 m at x 0.123)."""
    return 0.541 - (x + 0.023) * (0.160 / 0.146)


# where each control sits (FlightGear model axes, the pedestal's frame)
THR_X, THR_Z = 0.165, 0.522       # throttles: on the aft hump (0.139 to 0.2, top about 0.52)
PROP_X, PROP_Z = -0.035, 0.549    # propeller levers: on the ridge, forward of the cowl flap knobs (x -0.02 to 0.06)
MIX_Y, MIX_Z = 0.146, 0.30        # mixture levers: the copilot's side face, under the desk's edge
FEA_Y, FEA_Z = -0.146, 0.468     # feathering buttons: the pilot's side of the aft hump, where the pilot sees them
FEA_XS = [0.146, 0.161, 0.176, 0.191]   # engines 1..4, front to back
DIAL = (0.205, -0.05, 0.45)       # turbo boost dial: the aft face of the hump


def mix_x(i):
    return -0.04 + 0.04 * i


def objects():
    o = []
    o.append(Obj("quadrant.base", "grey").box((THR_X, 0, THR_Z - 0.008), (0.05, 0.21, 0.016)))
    o.append(Obj("quadrant.front", "grey").box((PROP_X, 0, PROP_Z - 0.008), (0.03, 0.21, 0.016)))
    for i, y in enumerate(YS):
        o.append(Obj("throttle%d" % (i + 1), "alu").box((THR_X, y, THR_Z + 0.045), (0.007, 0.010, 0.09))
                 .box((THR_X, y, THR_Z + 0.095), (0.016, 0.028, 0.016)))
        o.append(Obj("prop%d" % (i + 1), "black").box((PROP_X, y, PROP_Z + 0.035), (0.006, 0.009, 0.07))
                 .box((PROP_X, y, PROP_Z + 0.074), (0.014, 0.020, 0.014)))
        mx = mix_x(i)
        o.append(Obj("mixture%d" % (i + 1), "red").box((mx, MIX_Y, MIX_Z + 0.035), (0.007, 0.010, 0.07))
                 .box((mx, MIX_Y + 0.005, MIX_Z + 0.072), (0.016, 0.018, 0.016)))
        fx = FEA_XS[i]
        o.append(Obj("feather%d" % (i + 1), "red").cyl((fx, FEA_Y - 0.004, FEA_Z), "y", 0.0055, 0.010))
        o.append(Obj("feather%d.ring" % (i + 1), "alu").cyl((fx, FEA_Y + 0.002, FEA_Z), "y", 0.0072, 0.004))
    dx, dy, dz = DIAL
    o.append(Obj("turbodial.face", "black").cyl((dx, dy, dz), "x", 0.035, 0.006, n=24))
    for k in range(11):           # tick marks 0..10 over 270 degrees
        a = math.radians(-135 + 27 * k)
        t = Obj("turbodial.tick%d" % k, "red" if k >= 9 else "white")
        t.box((dx + 0.0035, dy + 0.029 * math.sin(a), dz + 0.029 * math.cos(a)), (0.002, 0.004, 0.004))
        o.append(t)
    o.append(Obj("turbodial.pointer", "white").box((dx + 0.005, dy, dz + 0.012), (0.004, 0.006, 0.026)))
    o.append(Obj("turbodial.knob", "alu").cyl((dx + 0.007, dy, dz), "x", 0.010, 0.010))
    return o


def write_ac(objs, path):
    s = "AC3Db\n"
    for name, (r, g, b) in MATS:
        s += ('MATERIAL "%s" rgb %.3f %.3f %.3f  amb %.3f %.3f %.3f  emis 0 0 0  spec 0.2 0.2 0.2  shi 20  trans 0\n'
              % (name, r, g, b, r, g, b))
    s += "OBJECT world\nkids %d\n" % len(objs) + "".join(x.ac() for x in objs)
    with open(path, "w") as fh:
        fh.write(s)


def tip(tid, label):
    return ("    <hovered><binding><command>set-tooltip</command><tooltip-id>%s</tooltip-id>"
            "<label>%s</label></binding></hovered>\n" % (tid, label))


def lever(name, prop, pivot, a0, a1, label, lo, hi, axis=(0, 1, 0), drag="vertical", factor=-1):
    x, y, z = pivot
    return (
        "  <animation>\n    <type>knob</type>\n    <object-name>%s</object-name>\n    <drag-direction>%s</drag-direction>\n"
        "    <action><binding><command>property-adjust</command><property>%s</property><factor>%s</factor>"
        "<min>%s</min><max>%s</max><wrap>false</wrap></binding></action>\n"
        "    <increase><binding><command>property-adjust</command><property>%s</property><step>0.05</step>"
        "<min>%s</min><max>%s</max><wrap>false</wrap></binding></increase>\n"
        "    <decrease><binding><command>property-adjust</command><property>%s</property><step>-0.05</step>"
        "<min>%s</min><max>%s</max><wrap>false</wrap></binding></decrease>\n%s"
        "  </animation>\n"
        "  <animation>\n    <type>rotate</type>\n    <object-name>%s</object-name>\n    <property>%s</property>\n"
        "    <interpolation><entry><ind>%s</ind><dep>%s</dep></entry><entry><ind>%s</ind><dep>%s</dep></entry>"
        "</interpolation>\n    <center><x-m>%s</x-m><y-m>%s</y-m><z-m>%s</z-m></center>\n"
        "    <axis><x>%d</x><y>%d</y><z>%d</z></axis>\n  </animation>\n"
        % (name, drag, prop, factor * 0.01, lo, hi, prop, lo, hi, prop, lo, hi, tip("mga-b17-" + name, label),
           name, prop, lo, a0, hi, a1, x, y, z, axis[0], axis[1], axis[2]))


def write_xml(path):
    s = ('<?xml version="1.0" encoding="UTF-8"?>\n<!-- B-17 engine controls (fgfs-mga b17-engines, GPL-2.0-or-later).\n'
         '     Written by aircraft/b17-engines/tools/make_controls.py; edit there. -->\n<PropertyList>\n'
         '  <path>engine-controls.ac</path>\n')
    for i, y in enumerate(YS):
        n = i + 1
        c = "/controls/engines/engine[%d]" % i
        # forward (toward the panel, -x) is open / high rpm / rich
        s += lever("throttle%d" % n, c + "/throttle", (THR_X, y, THR_Z), 25, -25,
                   "Throttle %d (drag or scroll)" % n, 0, 1)
        s += lever("prop%d" % n, c + "/propeller-pitch", (PROP_X, y, PROP_Z), 20, -20,
                   "Propeller %d: governor, 1,150 rpm back to 2,500 rpm forward" % n, 0, 1)
        s += lever("mixture%d" % n, c + "/mixture", (mix_x(i), MIX_Y, MIX_Z), 30, -30,
                   "Mixture %d: IDLE CUT-OFF back, AUTO-LEAN middle, AUTO-RICH forward" % n, 0, 1)
        s += ("  <animation>\n    <type>pick</type>\n    <object-name>feather%d</object-name>\n"
              "    <action><button>0</button><repeatable>false</repeatable>\n"
              "      <binding><command>property-assign</command><property>%s/mga-feather-button</property><value>1</value></binding>\n"
              "      <mod-up><binding><command>property-assign</command><property>%s/mga-feather-button</property><value>0</value></binding></mod-up>\n"
              "    </action>\n%s  </animation>\n" % (n, c, c, tip("mga-b17-feather%d" % n,
              "Feathering button %d: press to feather; with the blades feathered, hold to unfeather (let go at 800 rpm)" % n)))
        s += ("  <animation>\n    <type>translate</type>\n    <object-name>feather%d</object-name>\n"
              "    <property>/sim/mga-b17/engine[%d]/feathering-pump</property><factor>0.004</factor>\n"
              "    <axis><x>0</x><y>1</y><z>0</z></axis>\n  </animation>\n" % (n, i))
    s += lever("turbodial.knob", "/controls/engines/mga-turbo-dial", (DIAL[0] + 0.007, DIAL[1], DIAL[2]), 0, 0,
               "Turbo boost selector: 0 waste gates open, 8 takeoff (46 in), 9 and 10 emergency", 0, 10,
               axis=(1, 0, 0), drag="horizontal", factor=10)
    s += ("  <animation>\n    <type>rotate</type>\n    <object-name>turbodial.pointer</object-name>\n"
          "    <object-name>turbodial.knob</object-name>\n    <property>/controls/engines/mga-turbo-dial</property>\n"
          "    <factor>27</factor><offset-deg>-135</offset-deg>\n"
          "    <center><x-m>%s</x-m><y-m>%s</y-m><z-m>%s</z-m></center>\n"
          "    <axis><x>-1</x><y>0</y><z>0</z></axis>\n  </animation>\n") % (DIAL[0] + 0.005, DIAL[1], DIAL[2])
    s += "</PropertyList>\n"
    with open(path, "w") as fh:
        fh.write(s)


# ---------------------------------------------------------------- the Engines window
def write_dialog(path):
    out = []
    A = out.append
    A('<?xml version="1.0" encoding="UTF-8"?>')
    A('<!-- B-17 engines window (fgfs-mga b17-engines, GPL-2.0-or-later). Written by tools/make_controls.py. -->')
    A('<PropertyList>')
    A('  <name>mga-b17-engines</name>\n  <layout>vbox</layout>\n  <resizable>true</resizable>')
    A('  <group><layout>hbox</layout><empty><stretch>1</stretch></empty>'
      '<text><label>B-17 engines: start, turbos, propellers</label></text><empty><stretch>1</stretch></empty>'
      '<button><pref-width>16</pref-width><pref-height>16</pref-height><legend/><keynum>27</keynum><border>2</border>'
      '<binding><command>dialog-close</command></binding></button></group>')
    A('  <hrule/>')
    A('  <group><layout>table</layout>')
    r = [0]

    def lab(t):
        A('    <text><row>%d</row><col>0</col><halign>left</halign><label>%s</label></text>' % (r[0], t))

    def each(fn):
        for i in range(4):
            A(fn(i))

    def row():
        r[0] += 1

    A('    <text><row>0</row><col>0</col><label> </label></text>')
    each(lambda i: '    <text><row>0</row><col>%d</col><label>Engine %d</label></text>' % (i + 1, i + 1))

    def cb(name, fmt):
        row(); lab(name)
        each(lambda i: '    <checkbox><row>%d</row><col>%d</col><property>%s</property><live>true</live>'
             '<binding><command>dialog-apply</command></binding></checkbox>' % (r[0], i + 1, fmt % i))

    def txt(name, fmt, f):
        row(); lab(name)
        each(lambda i: '    <text><row>%d</row><col>%d</col><label>XXXXXXXXXXXX</label><format>%s</format>'
             '<property>%s</property><live>true</live></text>' % (r[0], i + 1, f, fmt % i))

    def sl(name, fmt, lo, hi, step=None):
        row(); lab(name)
        each(lambda i: '    <slider><row>%d</row><col>%d</col><pref-width>90</pref-width><min>%s</min><max>%s</max>%s'
             '<property>%s</property><live>true</live><binding><command>dialog-apply</command></binding></slider>'
             % (r[0], i + 1, lo, hi, ('<step>%s</step>' % step) if step else '', fmt % i))

    row(); lab("-- start (copilot's panel) --")
    row(); lab("Ignition (0 off, 1 L, 2 R, 3 both)")
    each(lambda i: ('    <group><row>%d</row><col>%d</col><layout>hbox</layout>'
                    '<button><legend>-</legend><pref-width>22</pref-width><binding><command>property-adjust</command>'
                    '<property>/controls/engines/engine[%d]/magnetos</property><step>-1</step><min>0</min><max>3</max></binding></button>'
                    '<text><label>X</label><format>%%d</format><property>/controls/engines/engine[%d]/magnetos</property><live>true</live></text>'
                    '<button><legend>+</legend><pref-width>22</pref-width><binding><command>property-adjust</command>'
                    '<property>/controls/engines/engine[%d]/magnetos</property><step>1</step><min>0</min><max>3</max></binding></button></group>')
         % (r[0], i + 1, i, i, i))
    cb("Booster pump", "/controls/engines/engine[%d]/fuel-pump")
    cb("Primer (on while priming)", "/controls/engines/engine[%d]/mga-primer")
    cb("START, energize (s key)", "/controls/engines/engine[%d]/starter")
    cb("MESH", "/controls/engines/engine[%d]/mga-mesh")
    txt("Flywheel", "/sim/mga-b17/engine[%d]/flywheel-norm", "%.2f")
    txt("Primer charge", "/sim/mga-b17/engine[%d]/prime-norm", "%.2f")
    row(); lab("-- quadrant --")
    sl("Throttle", "/controls/engines/engine[%d]/throttle", 0, 1)
    sl("Propeller (1,150 to 2,500 rpm)", "/controls/engines/engine[%d]/propeller-pitch", 0, 1)
    sl("Mixture (cut-off, lean, rich)", "/controls/engines/engine[%d]/mixture", 0, 1, 0.5)
    txt("Mixture position", "/sim/mga-b17/engine[%d]/mixture-position", "%s")
    row(); lab("-- feathering (buttons on the pedestal front) --")
    row(); lab("Feathering button (press)")
    each(lambda i: ('    <button><row>%d</row><col>%d</col><legend>Feather %d</legend>'
                    '<binding><command>property-assign</command><property>/controls/engines/engine[%d]/mga-feather-button</property><value>1</value></binding>'
                    '<binding><command>nasal</command><script>var t = maketimer(0.3, func setprop("/controls/engines/engine[%d]/mga-feather-button", 0)); '
                    't.singleShot = 1; t.start();</script></binding></button>') % (r[0], i + 1, i + 1, i, i))
    cb("Unfeather (hold on; off at 800 rpm)", "/controls/engines/engine[%d]/mga-unfeather-hold")
    txt("Blades (1 = feathered)", "/sim/mga-b17/engine[%d]/blade-feather-norm", "%.2f")
    row(); lab("-- engine --")
    txt("RPM", "/engines/engine[%d]/rpm", "%.0f")
    txt("Manifold (in Hg)", "/engines/engine[%d]/mp-inhg", "%.1f")
    txt("Fuel flow (gal/h)", "/engines/engine[%d]/fuel-flow-gph", "%.0f")
    A('  </group>')
    A('  <hrule/>')
    A('  <group><layout>hbox</layout><text><label>Turbo boost dial (8 takeoff, 9-10 emergency)</label></text>'
      '<slider><pref-width>200</pref-width><min>0</min><max>10</max><step>0.5</step><property>/controls/engines/mga-turbo-dial</property>'
      '<live>true</live><binding><command>dialog-apply</command></binding></slider>'
      '<text><label>XXXXX</label><format>%.1f</format><property>/controls/engines/mga-turbo-dial</property><live>true</live></text></group>')
    A('  <group><layout>hbox</layout><checkbox><label>Battery</label><property>/controls/electric/battery-switch</property>'
      '<live>true</live><binding><command>dialog-apply</command></binding></checkbox>'
      '<text><label>XXXXXXXXXX</label><format>bus %.1f V</format><property>/systems/electrical/volts</property><live>true</live></text>'
      '<empty><stretch>1</stretch></empty><button><legend>Copilot: start or stop the engines (})</legend>'
      '<binding><command>nasal</command><script>mgaB17.copilot();</script></binding></button></group>')
    A('  <group><layout>hbox</layout><text><label>' + 'X' * 70 + '</label><format>%s</format>'
      '<property>/sim/mga-b17/last-message</property><live>true</live></text></group>')
    A('</PropertyList>')
    with open(path, "w") as fh:
        fh.write("\n".join(out) + "\n")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    objs = objects()
    write_ac(objs, os.path.join(OUT, "engine-controls.ac"))
    write_xml(os.path.join(OUT, "engine-controls.xml"))
    write_dialog(DLG)
    print("wrote %d objects to %s, and %s" % (len(objs), OUT, DLG))
