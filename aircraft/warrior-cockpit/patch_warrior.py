#!/usr/bin/env python3
"""Warrior (FGAddon PA28) cockpit and walkaround items for fgfs-mga (GPL-2.0-or-later).

  patch_warrior.py install  [PA28 dir] [--backups DIR]    add or refresh everything below
  patch_warrior.py undo     [PA28 dir] [--backups DIR]    put back the files the install changed
  patch_warrior.py check    [PA28 dir]                    say what is in place, change nothing

PA28 dir defaults to ~/.fgfs/Aircraft/PA28, backups to ~/cosmic-fleet/backups (outside the aircraft folder,
so FlightGear never loads a backup copy as an aircraft). Every source check runs before the first write;
a source this script doesn't recognise is left alone and named. Running install twice changes nothing.

What it changes in the PA28 (all PA-28 variants share these files):
  PA28-main.xml                 loads Nasal/mga-cockpit.nas; PA28 > Utilities > Walkaround and cabin
  Systems/pa28-fcs.xml          seat belt around the control wheel holds the yoke (aft, ailerons level);
                                chocks or tie-downs hold the main wheels (brake summers)
  Sounds/sound.xml              stall horn also sounds when the lift detector vane is lifted, master on
  Models/Effects/Glass/*.eff    windshield and window frost and fog follow mga-cockpit.nas (were fixed at 0)
  Models/**.xml                 hover names on the switches, knobs, levers and breakers
  Systems/pa28-ground-reactions.xml  nose and main gear keep their stock spring and damping, and carry no load
                                once broken: a leg that meets the ground past its certified limit breaks
  PA28*.xml (the FDMs)          load Systems/mga-gear-limits.xml, which decides when a leg breaks
  Nasal/crash-stress.nas        each stock damage message shows once until Repair Aircraft (it repeated on every touch)
  Models/PA28-161-160.xml       daylight fill on the panel face, quadrant and console; loads the EL wire and underglow
  Systems/libraries.xml         the red LED map light joins the stock residual ambience (the panel lights' glow)
What it adds: Nasal/mga-cockpit.nas, gui/dialogs/mga-walkaround.xml, Models/mga-ramp/ (chocks, ropes),
Models/mga-cabin/ (EL wire, underglow), Systems/mga-gear-limits.xml.
"""
import hashlib
import json
import os
import re
import shutil
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
FILES = os.path.join(HERE, "files")
MARK = "fgfs-mga warrior-cockpit"
STATE_NAME = "warrior-cockpit-state.json"
VERSION = "1.3.1"   # bump when an edit below changes: install then undoes the old one first

# Hover names: object-name -> what a pilot calls it. Only real Warrior II items; where the FlightGear model
# has a knob that does nothing, the name says so.
TIPS = {
    "BAT.sw": "Master switch (battery)",
    "ALT.sw": "Alternator switch",
    "FuelPump": "Electric fuel pump",
    "LandingLight": "Landing light",
    "AntiCollLight.Fin": "Anti-collision light: beacon on the fin",
    "AntiCollLight.Wing": "Anti-collision lights: strobes on the wing tips",
    "PitotHeat": "Pitot heat",
    "NavDimmer": "Navigation lights (turn on)",
    "PanelDimmer": "Panel lights dimmer (cockpit lighting)",
    "paneldim.knob": "Dimmer knob (not wired in this FlightGear model)",
    "carbheat.lever": "Carburetor heat (pull for ON)",
    "cabinheat.lever": "Cabin heat",
    "defroster.lever": "Defroster (needs cabin heat on)",
    "throttle.lever": "Throttle",
    "mixture.lever": "Mixture (pull for idle cut-off)",
    "ParkingBrakeControl": "Parking brake",
    "annun.test.btn": "Annunciator panel: press to test",
    "avionics.primary.switch": "Avionics master",
    "avionics.secondary.switch": "Avionics master, secondary (emergency bus)",
    "RudderTrim": "Rudder trim",
    "doorF": "Cabin door (click to open or close; latch it in PA28 > Utilities > Walkaround and cabin)",
    "doorFint": "Cabin door (click to open or close; latch it in PA28 > Utilities > Walkaround and cabin)",
    "doorB": "Baggage door",
    "doorBint": "Baggage door",
    "ElevatorTrimControl": "Pitch trim wheel",
    "FlapControl": "Flap lever",
    "knob": "Fuel selector (OFF, LEFT, RIGHT)",
    "primer.pump": "Primer (push in and turn to lock)",
    "cb.altntrfield": "Circuit breaker: alternator field (push to reset)",
    "cb.fuelpump": "Circuit breaker: fuel pump (push to reset)",
    "cb.turnbank": "Circuit breaker: turn coordinator (push to reset)",
    "cb.trim": "Circuit breaker: electric trim (push to reset)",
    "cb.autopilot": "Circuit breaker: autopilot (push to reset)",
    "cb.transponder": "Circuit breaker: transponder (push to reset)",
    "ASI.knob": "Airspeed indicator TAS ring",
    "G5.powerbtn": "Garmin G5 power",
}
TIP_FILES = ["Models/SwitchPanel/SwitchPanel.xml", "Models/PA28-161-160.xml", "Models/FlapTrim/FlapTrim.xml",
             "Models/FuelSelector/FuelSelector.xml", "Models/PrimerPump/primer.xml", "Models/circuitbreakers.xml",
             "Models/Instruments/asi/asi.xml", "Models/Instruments/G5/G5.xml"]


def read(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read()


def add_tips(text, rel):
    """Add a <hovered> set-tooltip to each pick animation whose objects are in TIPS and that has none."""
    count = 0

    def one(m):
        nonlocal count
        block, plain = m.text, m.masked
        if not re.search(r"<type>\s*pick\s*</type>", plain) or "<hovered>" in plain:
            return block
        names = re.findall(r"<object-name>\s*(.*?)\s*</object-name>", plain)
        label = next((TIPS[n] for n in names if n in TIPS), None)
        if label is None or (rel != "Models/FuelSelector/FuelSelector.xml" and names == ["knob"]):
            return block
        count += 1
        tid = "mga-" + re.sub(r"[^a-z0-9]+", "-", names[0].lower()).strip("-")
        hov = ("\t\t<hovered><!-- %s -->\n\t\t\t<binding><command>set-tooltip</command><tooltip-id>%s</tooltip-id>"
               "<label>%s</label></binding>\n\t\t</hovered>\n\t" % (MARK, tid, label))
        i = block.rfind("</animation>")
        return block[:i] + hov + block[i:]

    # animations outside comments (a comment inside an animation stays as it is)
    masked = re.sub(r"<!--.*?-->", lambda m: " " * len(m.group(0)), text, flags=re.S)
    spans = [m.span() for m in re.finditer(r"<animation>.*?</animation>", masked, flags=re.S)]
    out = text
    for a, b in reversed(spans):
        out = out[:a] + one(_Block(out[a:b], masked[a:b])) + out[b:]
    return out, count


class _Block:
    """An animation's text, and the same text with its comments blanked for matching."""
    def __init__(self, text, masked):
        self.text, self.masked = text, masked

    def group(self, _):
        return self


def patch_main(t):
    if MARK in t:
        return t
    if t.count("\t</nasal>") != 1 or t.count("<label>Utilities</label>") != 1:
        raise ValueError("PA28-main.xml: no single </nasal> or Utilities menu")
    t = t.replace("\t</nasal>", "\t\t<mgaCockpit> <!-- %s -->\n\t\t\t<file>Aircraft/PA28/Nasal/mga-cockpit.nas</file>\n"
                  "\t\t</mgaCockpit>\n\t</nasal>" % MARK, 1)
    m = re.search(r"<label>Utilities</label>\s*<enabled[^>]*>true</enabled>", t)
    if not m:
        raise ValueError("PA28-main.xml: Utilities menu not in the expected form")
    item = ("\n\t\t\t\t\t<item> <!-- %s -->\n\t\t\t\t\t\t<label>Walkaround and cabin</label>\n"
            "\t\t\t\t\t\t<binding><command>nasal</command><script>mgaCockpit.dialog();</script></binding>\n"
            "\t\t\t\t\t</item>" % MARK)
    return t[:m.end()] + item + t[m.end():]


def patch_fcs(t):
    if MARK in t:
        return t
    need = ["<input>/controls/flight/aileron</input>", "<input>/controls/flight/elevator</input>",
            '<summer name="fcs/left-brake-summer">', '<summer name="fcs/right-brake-summer">',
            '<channel name="Control Inputs">', '<system name="PA28: FCS">']
    for n in need:
        if t.count(n) != 1:
            raise ValueError("Systems/pa28-fcs.xml: expected one %s" % n)
    lock = ("<channel name=\"Control Inputs\">\n\t\t<!-- %s: a seat belt around the control wheel holds it aft with the"
            " ailerons level, as pilots secure a PA-28 that has no gust lock -->\n"
            "\t\t<switch name=\"fcs/mga-aileron-in\">\n\t\t\t<default value=\"/controls/flight/aileron\"/>\n"
            "\t\t\t<test value=\"0\">\n\t\t\t\t/controls/mga/yoke-belted eq 1\n\t\t\t</test>\n\t\t</switch>\n"
            "\t\t<switch name=\"fcs/mga-elevator-in\">\n\t\t\t<default value=\"/controls/flight/elevator\"/>\n"
            "\t\t\t<test value=\"-0.6\">\n\t\t\t\t/controls/mga/yoke-belted eq 1\n\t\t\t</test>\n\t\t</switch>\n"
            % MARK)
    t = t.replace('<system name="PA28: FCS">', '<system name="PA28: FCS">\n\t<!-- %s: made here so JSBSim finds them -->\n'
                  '\t<property value="0">/controls/mga/yoke-belted</property>\n'
                  '\t<property value="0">/controls/mga/wheel-hold</property>' % MARK, 1)
    t = t.replace('<channel name="Control Inputs">\n', lock, 1)
    t = t.replace("<input>/controls/flight/aileron</input>", "<input>fcs/mga-aileron-in</input>", 1)
    t = t.replace("<input>/controls/flight/elevator</input>", "<input>fcs/mga-elevator-in</input>", 1)
    for side in ("left", "right"):
        a = '<summer name="fcs/%s-brake-summer">' % side
        t = t.replace(a, a + "\n\t\t\t<input>/controls/mga/wheel-hold</input> <!-- %s: chocks or tie-downs -->" % MARK, 1)
    return t


def patch_sound(t):
    if MARK in t:
        return t
    m = re.search(r"<name>stall warning</name>.*?<condition>", t, flags=re.S)
    if not m:
        raise ValueError("Sounds/sound.xml: no stall warning sound")
    end = t.find("</condition>", m.end())
    if end < 0:
        raise ValueError("Sounds/sound.xml: stall warning condition not closed")
    test = ("<or> <!-- %s: or the lift detector vane lifted by hand, master on -->\n"
            "\t\t\t\t<and><property>/controls/mga/stall-vane-test</property>"
            "<greater-than><property>/systems/electrical/bus/main</property><value>8</value></greater-than></and>\n"
            % MARK)
    return t[:m.end()] + test + t[m.end():end] + "</or>" + t[end:]


def patch_glass(t, rel):
    if MARK in t:
        return t
    which = "front" if rel.endswith("interior_glass_front.eff") else "side"
    if t.count("<frost-level>0</frost-level>") != 1 or t.count("<fog-level>0</fog-level>") != 1:
        raise ValueError("%s: frost and fog levels are not the fixed 0 this script expects" % rel)
    t = t.replace("<frost-level>0</frost-level>",
                  "<frost-level type=\"float\"><use>/sim/mga-cockpit/glass/%s-frost</use></frost-level> <!-- %s -->"
                  % (which, MARK), 1)
    return t.replace("<fog-level>0</fog-level>",
                     "<fog-level type=\"float\"><use>/sim/mga-cockpit/glass/%s-fog</use></fog-level>" % which, 1)


GEAR = [("NOSE", 0, "nose"), ("LEFT_MAIN", 1, "left"), ("RIGHT_MAIN", 2, "right")]


def strut_force(unit, flag, k, c, cr, indent):
    """JSBSim strut_force with the stock linear spring and damping (FGLGear's own formula), and 0 once broken."""
    cv = "gear/unit[%d]/compression-velocity-fps" % unit
    cl = "gear/unit[%d]/compression-ft" % unit
    i = indent
    lines = [
        "<strut_force> <!-- %s: the stock spring and damping, and no load once this leg has broken -->" % MARK,
        "\t<function>", "\t\t<ifthen>", "\t\t\t<or>",
        "\t\t\t\t<eq><property>crash-stress/mga-%s-gear-broken</property><value>1</value></eq>" % flag,
        "\t\t\t\t<and>",
        "\t\t\t\t\t<gt><property>simulation/sim-time-sec</property><value>0.25</value></gt>",
        "\t\t\t\t\t<eq><property>crash-stress/mga-gear-armed</property><value>1</value></eq>",
        "\t\t\t\t\t<gt><property>%s</property><property>crash-stress/mga-gear-limit-fps</property></gt>" % cv,
        "\t\t\t\t</and>", "\t\t\t</or>",
        "\t\t\t<value>0</value>",
        "\t\t\t<product>", "\t\t\t\t<value>-1</value>", "\t\t\t\t<sum>",
        "\t\t\t\t\t<product><value>%s</value><property>%s</property></product>" % (k, cl),
        "\t\t\t\t\t<ifthen>",
        "\t\t\t\t\t\t<ge><property>%s</property><value>0</value></ge>" % cv,
        "\t\t\t\t\t\t<product><value>%s</value><property>%s</property></product>" % (c, cv),
        "\t\t\t\t\t\t<product><value>%s</value><property>%s</property></product>" % (cr, cv),
        "\t\t\t\t\t</ifthen>", "\t\t\t\t</sum>", "\t\t\t</product>",
        "\t\t</ifthen>", "\t</function>", "</strut_force>"]
    return "\n".join(i + l for l in lines) + "\n"


def patch_ground(t):
    if MARK in t:
        return t
    for name, unit, flag in GEAR:
        m = re.search(r'<contact type="BOGEY" name="%s">(.*?)</contact>' % name, t, flags=re.S)
        if not m or t.count('name="%s"' % name) != 1:
            raise ValueError("Systems/pa28-ground-reactions.xml: no single BOGEY contact %s" % name)
        body = m.group(1)
        vals = []
        for tag, unit_name in (("spring_coeff", "LBS/FT"), ("damping_coeff", "LBS/FT/SEC"),
                               ("damping_coeff_rebound", "LBS/FT/SEC")):
            v = re.findall(r'\n([ \t]*)<%s unit="%s">\s*([0-9.]+)\s*</%s>' % (tag, unit_name, tag), body)
            if len(v) != 1:
                raise ValueError("Systems/pa28-ground-reactions.xml: %s %s is not one linear value in %s"
                                 % (name, tag, unit_name))
            vals.append(v[0])
        indent = vals[0][0]
        k, c, cr = (v[1] for v in vals)
        new = re.sub(r'\n[ \t]*<spring_coeff .*?</damping_coeff_rebound>', "\n" + strut_force(unit, flag, k, c, cr, indent)
                     .rstrip("\n"), body, count=1, flags=re.S)
        if new == body:
            raise ValueError("Systems/pa28-ground-reactions.xml: %s spring and damping not in the stock order" % name)
        t = t[:m.start(1)] + new + t[m.end(1):]
    return t


def fdm_files(d):
    """The FDM files that use the shared ground reactions (every PA28 variant in this folder)."""
    out = []
    for f in sorted(os.listdir(d)):
        p = os.path.join(d, f)
        if f.endswith(".xml") and os.path.isfile(p) and not os.path.islink(p):
            t = read(p)
            if "<fdm_config" in t and 'ground_reactions file="Systems/pa28-ground-reactions"' in t:
                out.append(f)
    return out


def patch_fdm(t, rel):
    if MARK in t:
        return t
    line = '\t<system file="pa28-crash-stress"/>'
    if t.count(line) != 1:
        raise ValueError("%s: no single %s" % (rel, line.strip()))
    return t.replace(line, line + '\n\t<system file="mga-gear-limits"/> <!-- %s: gear that breaks -->' % MARK, 1)


def patch_crash_messages(t):
    if MARK in t:
        return t
    old = "var damage_message = func ( part ) {\n\tscreen.log.write( messages[part] );\n}"
    reset = "\treset: func() {\n"
    if t.count(old) != 1 or t.count(reset) != 1:
        raise ValueError("Nasal/crash-stress.nas: damage_message or reset not in the stock form")
    new = ("var shown = {}; # %s: each damage message once until Repair Aircraft (the stock one repeated on every touch)\n"
           "var damage_message = func ( part ) {\n\tif (contains(shown, part)) return;\n\tshown[part] = 1;\n"
           "\tscreen.log.write( messages[part] );\n}" % MARK)
    t = t.replace(old, new, 1)
    return t.replace(reset, reset + "\t\tshown = {};\n", 1)


FILL_PROP = "sim/mga-cockpit/daylight-fill"


def patch_panel_fill(t):
    """Daylight fill on the panel face (the stock finish animation) and on the quadrant and lower console."""
    if FILL_PROP in t:
        return t
    old = "\t\t<texture-prop>options/panel-texture-path</texture-prop>\n\t\t<texture>panel-white.png</texture>\n\t</animation>"
    anchor = "\t<!-- Define Parts for Crash and Stress -->"
    if t.count(old) != 1 or t.count(anchor) != 1:
        raise ValueError("Models/PA28-161-160.xml: panel finish animation or crash parts comment not found once")
    emis = ("\t\t<emission> <!-- %s: daylight fill, mga-cockpit.nas -->\n\t\t\t<red>1.0</red>\n\t\t\t<green>0.97</green>\n"
            "\t\t\t<blue>0.92</blue>\n\t\t\t<factor-prop>%s</factor-prop>\n\t\t</emission>\n" % (MARK, FILL_PROP))
    t = t.replace(old, old.replace("\t</animation>", emis + "\t</animation>"), 1)
    quad = ("\t<animation> <!-- %s: daylight fill on the quadrant and console, mga-cockpit.nas -->\n"
            "\t\t<type>material</type>\n\t\t<object-name>panel.quadrant</object-name>\n"
            "\t\t<object-name>panel.console</object-name>\n" % MARK
            + emis.replace("1.0</red>", "0.6</red>").replace("0.97</green>", "0.58</green>").replace("0.92</blue>", "0.55</blue>")
            + "\t</animation>\n\n")
    return t.replace(anchor, quad + anchor, 1)


RA = {"Red": "4.0", "Green": "0.4", "Blue": "0.25"}


def patch_libraries(t):
    """Red map light into the stock residual-ambience filters (they carry the panel lights' glow)."""
    if "mga-cockpit/maplight-norm" in t:
        return t
    for colour, k in RA.items():
        head = "<name>RGB %s Factor combined</name>" % colour
        i = t.find(head)
        old = "\t\t\t\t\t<property>/controls/lighting/panel-norm</property>\n\t\t\t\t</sum>"
        j = t.find(old, i)
        if i < 0 or j < 0 or t.count(head) != 1:
            raise ValueError("Systems/libraries.xml: residual ambience filter %s not in the expected form" % colour)
        new = ("\t\t\t\t\t<property>/controls/lighting/panel-norm</property>\n"
               "\t\t\t\t\t<product> <!-- %s: red LED map light -->\n\t\t\t\t\t\t<value>%s</value>\n"
               "\t\t\t\t\t\t<property>/sim/mga-cockpit/maplight-norm</property>\n\t\t\t\t\t</product>\n"
               "\t\t\t\t</sum>" % (MARK, k))
        t = t[:j] + new + t[j + len(old):]
    return t


def patch_elwire_model(t):
    """Load the EL-wire pinstripe and the underglow into the Warrior model."""
    if "mga-cabin/elwire.xml" in t:
        return t
    if t.count("\n</PropertyList>") != 1:
        raise ValueError("Models/PA28-161-160.xml: no single </PropertyList>")
    return t.replace("\n</PropertyList>", "\n\t<model> <!-- %s: EL-wire pinstripe, off by default -->\n"
                     "\t\t<name>mga-elwire</name>\n\t\t<path>Aircraft/PA28/Models/mga-cabin/elwire.xml</path>\n"
                     "\t</model>\n\t<model> <!-- %s: underglow, off by default -->\n"
                     "\t\t<name>mga-underglow</name>\n\t\t<path>Aircraft/PA28/Models/mga-cabin/underglow.xml</path>\n"
                     "\t</model>\n</PropertyList>" % (MARK, MARK), 1)


def edits(d):
    """Every change as rel -> new text, worked out before anything is written. Raises ValueError."""
    out = {}

    def get(rel):
        p = os.path.join(d, rel)
        if os.path.islink(p) or not os.path.isfile(p):
            raise ValueError("missing or a symlink: " + p)
        return read(p)

    out["PA28-main.xml"] = patch_main(get("PA28-main.xml"))
    out["Systems/pa28-fcs.xml"] = patch_fcs(get("Systems/pa28-fcs.xml"))
    out["Sounds/sound.xml"] = patch_sound(get("Sounds/sound.xml"))
    out["Nasal/crash-stress.nas"] = patch_crash_messages(get("Nasal/crash-stress.nas"))
    out["Systems/pa28-ground-reactions.xml"] = patch_ground(get("Systems/pa28-ground-reactions.xml"))
    fdms = fdm_files(d)
    if not fdms:
        raise ValueError("no PA28 FDM file uses Systems/pa28-ground-reactions.xml")
    for rel in fdms:
        out[rel] = patch_fdm(get(rel), rel)
    for rel in ("Models/Effects/Glass/interior_glass_front.eff", "Models/Effects/Glass/interior_glass.eff"):
        out[rel] = patch_glass(get(rel), rel)
    for rel in TIP_FILES:
        if not os.path.isfile(os.path.join(d, rel)):
            continue                              # an older PA28 without that instrument
        t = out.get(rel, get(rel))
        if MARK not in t:
            t, _ = add_tips(t, rel)
        out[rel] = t
    if os.path.isfile(os.path.join(d, "Models/PA28-161-160.xml")):
        out["Models/PA28-161-160.xml"] = patch_elwire_model(patch_panel_fill(
            out.get("Models/PA28-161-160.xml") or get("Models/PA28-161-160.xml")))
    out["Systems/libraries.xml"] = patch_libraries(get("Systems/libraries.xml"))
    return out


def added_files():
    out = []
    for root, _, files in os.walk(FILES):
        for f in files:
            out.append(os.path.relpath(os.path.join(root, f), FILES))
    return sorted(out)


def sha(path):
    with open(path, "rb") as fh:
        return hashlib.sha256(fh.read()).hexdigest()


def atomic_write(path, text=None, src=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".mga-tmp"
    if src:
        shutil.copyfile(src, tmp)
    else:
        with open(tmp, "w", encoding="utf-8") as fh:
            fh.write(text)
    if os.path.exists(path):
        shutil.copymode(path, tmp)
    os.replace(tmp, path)


def state_path(backups):
    return os.path.join(backups, STATE_NAME)


def install(d, backups):
    try:
        new = edits(d)
    except ValueError as e:
        sys.exit("not installed: %s; nothing changed" % e)
    st_p = state_path(backups)
    state = json.load(open(st_p)) if os.path.isfile(st_p) else None
    if state and os.path.realpath(state.get("aircraft", "")) != os.path.realpath(d):
        state = None
    if state and state.get("version") != VERSION:
        print("warrior-cockpit: replacing version %s with %s" % (state.get("version"), VERSION))
        undo(d, backups)
        state = None
        try:
            new = edits(d)
        except ValueError as e:
            sys.exit("not installed after undoing the old version: %s" % e)
    changed = [r for r, txt in new.items() if read(os.path.join(d, r)) != txt]
    adds = [r for r in added_files() if not os.path.isfile(os.path.join(d, r))
            or sha(os.path.join(d, r)) != sha(os.path.join(FILES, r))]
    if not changed and not adds:
        print("warrior-cockpit: already in place, nothing changed")
        return 0
    if state is None:
        bk = os.path.join(backups, "warrior-cockpit-" + time.strftime("%Y%m%d-%H%M%S"))
        state = {"aircraft": d, "backup": bk, "changed": [], "added": [], "version": VERSION}
    bk = state["backup"]
    for r in changed:
        if r not in state["changed"]:          # keep the first, untouched copy
            os.makedirs(os.path.dirname(os.path.join(bk, r)), exist_ok=True)
            shutil.copy2(os.path.join(d, r), os.path.join(bk, r))
            state["changed"].append(r)
    for r in adds:
        if not os.path.exists(os.path.join(d, r)) and r not in state["added"]:
            state["added"].append(r)
        sub = os.path.dirname(r)
        while sub and not os.path.isdir(os.path.join(d, sub)):
            state.setdefault("dirs", []).append(sub)
            sub = os.path.dirname(sub)
    os.makedirs(backups, exist_ok=True)
    with open(st_p, "w") as fh:
        json.dump(state, fh, indent=1)
    for r in changed:
        atomic_write(os.path.join(d, r), text=new[r])
        print("patched", r)
    for r in adds:
        atomic_write(os.path.join(d, r), src=os.path.join(FILES, r))
        print("added", r)
    print("backup of the changed files:", bk)
    print("undo: python3 -I %s undo %s --backups %s" % (os.path.abspath(__file__), d, backups))
    return 0


def undo(d, backups):
    st_p = state_path(backups)
    if not os.path.isfile(st_p):
        print("warrior-cockpit: nothing to undo")
        return 0
    state = json.load(open(st_p))
    for r in state["changed"]:
        src = os.path.join(state["backup"], r)
        if not os.path.isfile(src):
            sys.exit("backup missing: %s; nothing more changed" % src)
    for r in state["changed"]:
        atomic_write(os.path.join(d, r), src=os.path.join(state["backup"], r))
        print("restored", r)
    for r in state["added"]:
        p = os.path.join(d, r)
        if os.path.isfile(p):
            os.remove(p)
            print("removed", r)
    for sub in sorted(state.get("dirs", []), key=len, reverse=True):
        p = os.path.join(d, sub)
        if os.path.isdir(p) and not os.listdir(p):
            os.rmdir(p)
    os.replace(st_p, st_p + ".undone-" + time.strftime("%Y%m%d-%H%M%S"))
    return 0


def check(d):
    try:
        new = edits(d)
    except ValueError as e:
        print("cannot install: %s" % e)
        return 1
    todo = [r for r, txt in new.items() if read(os.path.join(d, r)) != txt]
    todo += [r for r in added_files() if not os.path.isfile(os.path.join(d, r))
             or sha(os.path.join(d, r)) != sha(os.path.join(FILES, r))]
    print("warrior-cockpit: in place" if not todo else "warrior-cockpit: %d files to change: %s" % (len(todo), ", ".join(todo)))
    return 0 if not todo else 3


def main(argv):
    if not argv or argv[0] not in ("install", "undo", "check"):
        sys.exit(__doc__)
    cmd, rest = argv[0], argv[1:]
    backups = os.path.expanduser("~/cosmic-fleet/backups")
    if "--backups" in rest:
        i = rest.index("--backups")
        backups = os.path.abspath(rest[i + 1])
        del rest[i:i + 2]
    d = os.path.realpath(os.path.expanduser(rest[0] if rest else "~/.fgfs/Aircraft/PA28"))
    if not os.path.isfile(os.path.join(d, "PA28-main.xml")):
        sys.exit("no FGAddon PA28 in %s" % d)
    return {"install": lambda: install(d, backups), "undo": lambda: undo(d, backups), "check": lambda: check(d)}[cmd]()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
