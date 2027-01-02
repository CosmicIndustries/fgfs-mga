#!/usr/bin/env python3
"""Write files/Systems/b17-yasim.xml: FGAddon B-17 r22056's YASim file with the engines, turbos and propellers
of a B-17G (fgfs-mga, GPL-2.0-or-later; the B-17 files are BARANGER Emmanuel's, GPL-2.0).

  python3 -I make_fdm.py STOCK_b17-yasim.xml OUT.xml

Only the approach and cruise control settings, the four propeller/engine blocks and two payload weights
change; the airframe (fuselage, wing, tail, gear, tanks, ballast) is the stock one. Sources in ../README.md.
"""
import re
import sys

# Per engine: [label, x, y, z, actionpt x]. Stock positions.
ENG = [("left exterior", "7.398", "6.505", "-0.184", "7.839"),
       ("left interior", "7.973", "3.021", "-0.585", "8.420"),
       ("right interior", "7.973", "-3.021", "-0.585", "8.420"),
       ("right exterior", "7.398", "-6.505", "-0.184", "7.839")]
M = "/fdm/yasim/mga-b17/engine[%d]"     # written every frame by Nasal/mga-b17-engines.nas

HEAD = """  <!-- Engines (fgfs-mga b17-engines 1.0.0, 2027-01-01): four Wright R-1820-97 Cyclones with GE turbo-
       superchargers and Hamilton Standard Hydromatic props, as on the B-17G. Sources: aircraft/b17-engines/README.md
       in fgfs-mga.
         engine   1,200 hp at 2,500 rpm and 46 in Hg for takeoff (303rd BG engine SOP: 2500 rpm, turbos 45 in;
                  WW2 bomber redline 46.0 in for 5 min). eng-power 1273 is the power at the 50 in reference
                  (dial 10, emergency), which gives 1,199 hp at 46 in at sea level in YASim's engine.
                  1,823 cu in, 6.45:1 (Wright R-1820 data).
         turbo    turbo-mul 4.2 holds 46 in to 25,000 ft (military rating to 25,000 ft) and loses about 1.7 in
                  per 1,000 ft above it (pilot notes: about 1.5 in per 1,000 ft). The turbo dial (0 to 10, 8 for
                  takeoff) sets the waste gate limit through WASTEGATE; BOOST is 0 with the dial at 0.
                  YASim has no intercooler, so 46 in at 25,000 ft gives about 1,090 hp, 9% under the rating.
         mixture  written by the Nasal carburettor: idle cut-off, auto-lean, auto-rich (fuel flows of the 486th
                  BG cruise table), and the primer.
         props    11 ft 7 in Hamilton Standard on a 16:9 reduction (0.5625), governed 1,150 to 2,500 engine
                  rpm. YASim's solver (PropEngine::stabilize) reads min-rpm and max-rpm as engine rpm, but in
                  flight (PropEngine::integrate) as propeller rpm, so with a reduction gear the solver runs the
                  engines at 1,406 rpm and solves far too little drag (the B-17 then flew 300+ kt at 25,000 ft
                  on the bench). So the reduction is folded into an equivalent propeller on the engine shaft:
                  gear-ratio 1, radius 1.765 m x 0.5625 = 0.993 m and moment 155 x 0.5625, which gives the same
                  tip speed, advance ratio, thrust and engine-side torque as the real one at every rpm. The Nasal
                  maps the lever into the governor range and sends the governor to its bottom to feather.
                  Full feathering: PROPFEATHER (no thrust) and the coarse stop, 30: a dead,
                  feathered propeller then winds down to YASim's friction floor near 60 rpm (at 8 it kept 130 rpm).
                  YASim's governor runs the other way with a dead engine, so the Nasal steers it to coarsen. The fine (low-pitch) stop is an estimate,
                  1.0 of YASim's design pitch, set by the ground run-up on a standalone YASim test: 46 in at dial 8
                  governs at 2,500 rpm with the brakes on (303rd BG SOP), 28 in stays below the governor (about
                  2,000 rpm, so the magneto check shows a drop), and a cracked throttle idles near 850 rpm. At
                  YASim's default 0.25 the engines ran 2,000 rpm at a cracked throttle.
  -->
"""


def prop(i):
    lab, x, y, z, ax = ENG[i]
    m = M % i
    return """  <!-- Engine %d %s -->
  <propeller x="%s" y="%s" z="%s"
             mass         = "1184"
             radius       = "0.993"
             moment       = "87.2"
             cruise-alt   = "25000"
             cruise-power = "1090"
             cruise-speed = "249"
             cruise-rpm   = "2500"
             takeoff-power= "1199"
             takeoff-rpm  = "2500"
             gear-ratio   = "1"
             min-rpm      = "20"
             max-rpm      = "2500"
             fine-stop    = "1.0"
             coarse-stop  = "30">
             <actionpt x="%s" y="%s" z="%s"/>
             <control-input control="ADVANCE"     axis="%s/advance"/>
             <control-input control="PROPFEATHER" axis="%s/feather"/>
             <piston-engine eng-power    = "1273"
                            eng-rpm      = "2500"
                            displacement = "1823"
                            compression  = "6.45"
                            turbo-mul    = "4.2"
                            wastegate-mp = "50"
                            turbo-lag    = "3">
                            <control-input control="THROTTLE"  axis="/controls/engines/engine[%d]/throttle"/>
                            <control-input control="STARTER"   axis="%s/starter"/>
                            <control-input control="MAGNETOS"  axis="%s/magnetos"/>
                            <control-input control="MIXTURE"   axis="%s/mixture"/>
                            <control-input control="BOOST"     axis="%s/boost"/>
                            <control-input control="WASTEGATE" axis="%s/wastegate"/>
             </piston-engine>
  </propeller>
""" % (i + 1, lab, x, y, z, ax, y, z, m, m, i, m, m, m, m, m)


def settings(thr, boost, wg, mix, adv):
    s = ""
    for i in range(4):
        s += '    <control-setting axis="/controls/engines/engine[%d]/throttle" value="%s"/>\n' % (i, thr)
    for i in range(4):
        m = M % i
        for k, v in (("boost", boost), ("wastegate", wg), ("mixture", mix), ("advance", adv), ("feather", "0"),
                     ("magnetos", "3")):
            s += '    <control-setting axis="%s/%s" value="%s"/>\n' % (m, k, v)
    return s


def transform(t):
    """The stock FGAddon B-17 YASim text -> the B-17G engines version."""
    # approach: stock speed and AoA, throttle 0.3, no turbo, auto-rich, props full forward
    a0 = t.index("<approach"); a1 = t.index("</approach>")
    ap = t[a0:a1]
    ap = ap[:ap.index(">") + 1] + "\n" + settings("0.3", "0", "0", "1", "1") + \
        '    <control-setting axis="/controls/flight/flaps" value="1"/>\n' \
        '    <control-setting axis="/controls/gear/gear-down" value="1"/>\n' \
        '    <solve-weight idx="0" weight="2000"/>\n    <solve-weight idx="1" weight="0"/>\n  '
    t = t[:a0] + ap + t[a1:]
    # cruise: 287 mph TAS (249 kt) at 25,000 ft at military power (Sally B / AAF figure), 2,500 rpm, 46 in
    c0 = t.index("<cruise"); c1 = t.index("</cruise>")
    cr = '<cruise            speed="249" alt="25000"                            fuel="0.75">\n' + \
        settings("1", "1", "0.92", "1", "1") + \
        '    <control-setting axis="/controls/flight/flaps" value="0"/>\n' \
        '    <control-setting axis="/controls/gear/gear-down" value="0"/>\n' \
        '    <solve-weight idx="0" weight="2000"/>\n    <solve-weight idx="1" weight="6000"/>\n  '
    t = t[:c0] + cr + t[c1:]
    # engines: from the first "<!-- Engine left exterior-->" to the left wheel
    e0 = t.index("  <!-- Engine left exterior-->"); e1 = t.index("  <!-- Left wheel -->")
    t = t[:e0] + HEAD + "".join(prop(i) for i in range(4)) + "\n" + t[e1:]
    # payload: crew and bombs (weights the solver uses; set in the Fuel and Payload dialog)
    w = ('  <!-- payload (fgfs-mga b17-engines): crew of ten, 2,000 lb, spread nose to tail (about x 2.4); bomb load, 6,000 lb in the cruise solve -->\n'
         '  <weight x="2.400" y="0.000" z="0.000" mass-prop="/sim/weight[0]/weight-lb"/>\n'
         '  <weight x="2.500" y="0.000" z="-0.500" mass-prop="/sim/weight[1]/weight-lb"/>\n\n  <ballast')
    t = t.replace("  <ballast", w, 1)
    return t


def main(src, out):
    t = transform(open(src, encoding="iso-8859-1").read())
    open(out, "w", encoding="iso-8859-1").write(t)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
