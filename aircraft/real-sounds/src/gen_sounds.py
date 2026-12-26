#!/usr/bin/env python3
"""Engine sounds from real recordings for FlightGear aircraft (see ../CREDITS.md).

As a module:
  sound_xml(engines, base=None, base_dir=None, drop=())  -> FlightGear sound XML text
     engines: list of (index, kind) with kind piston | turboprop | turbojet | none
     base:    an existing sound file to keep everything from except its engine sounds;
              entries whose <path> matches one of `drop` (substring, case-insensitive)
              are removed, and their <position> is reused for the same engine index.
     base_dir: the base file's own folder as an Aircraft/... path, for its relative paths.
As a script:
  gen_sounds.py ACROOT    write the fleet's sound files (see FLEET) into ACROOT/<dir>/

Pack (installed into each plane's own Sounds/real/): piston-idle, piston-cruise, piston-start,
turboprop, gear-horn (the turbojet kind needs a turbojet.wav added beside them). All 44.1 kHz 16-bit mono, levelled, loops seamless. Any WAV a sound
file still references that is under 8 KB is copied lengthened to Sounds/real/aax/,
because FlightGear's AeonWave backend cannot load files that short.
"""
import copy, os, re, sys, wave
import xml.etree.ElementTree as ET

def pack(d):
    """FlightGear finds Aircraft/<dir>/... only inside an aircraft folder, so each plane carries its own copy."""
    return "Aircraft/%s/Sounds/real/" % d
MIN_DATA_BYTES = 8192

# Reference speeds of the recordings: pitch 1.0 at these values.
PISTON_IDLE_RPM = 950.0     # Piper, ground idle before run-up (cabin)
PISTON_CRUISE_RPM = 2250.0  # Cessna 172S, Lycoming IO-360-L2A, 2250 rpm cruise (outside)


def _el(tag, text=None, **children):
    e = ET.Element(tag)
    if text is not None:
        e.text = str(text)
    for k, v in children.items():
        e.append(v if isinstance(v, ET.Element) else _el(k.replace("_", "-"), v))
    return e


def _scaled(tag, prop, factor, offset, lo, hi):
    """A <volume> or <pitch> that is clamp(factor * prop + offset, lo, hi), written as a <table>.

    SimGear 2024.1 does not read factor/offset/min/max that way: it clamps factor * prop first, ADDS the
    offset outside the clamp, and for a negative factor drops the sign (xmlsound.cxx, "Hack!"). Written
    with plain factor/offset, the idle loop's fade-out went UP with rpm and stayed at full volume, and
    every ramp with an offset (turboprop, wind, roll) played too loud or too high. A table holds its end
    values outside its entries, so two entries give exactly the clamped straight line."""
    e = ET.Element(tag)
    ex = ET.SubElement(e, "expression")
    t = ET.SubElement(ex, "table")
    ET.SubElement(t, "property").text = prop
    if factor == 0:
        pts = [(0.0, min(max(offset, lo), hi))]
    else:
        pts = sorted([((lo - offset) / factor, lo), ((hi - offset) / factor, hi)])
    for x, y in pts:
        en = ET.SubElement(t, "entry")
        ET.SubElement(en, "ind").text = "%.10g" % x
        ET.SubElement(en, "dep").text = "%.10g" % y
    return e


def _cond(*props):
    c = ET.Element("condition")
    parent = c
    if len(props) > 1:
        parent = ET.SubElement(c, "and")
    for p in props:
        if p.startswith("!"):
            n = ET.SubElement(parent, "not"); ET.SubElement(n, "property").text = p[1:]
        else:
            ET.SubElement(parent, "property").text = p
    return c


def _above(prop, value):
    c = ET.Element("condition")
    g = ET.SubElement(c, "greater-than")
    ET.SubElement(g, "property").text = prop
    ET.SubElement(g, "value").text = str(value)
    return c


def _fx(group, name, mode, path, cond, volume=None, pitch=None, position=None):
    e = ET.Element(group)
    ET.SubElement(e, "name").text = name
    ET.SubElement(e, "mode").text = mode
    ET.SubElement(e, "path").text = path
    e.append(cond)
    if volume is not None: e.append(volume)
    if pitch is not None: e.append(pitch)
    if position is not None:
        e.append(copy.deepcopy(position))
        ET.SubElement(e, "reference-dist").text = "10"
        ET.SubElement(e, "max-dist").text = "3000"
    return e


def engine_fx(idx, kind, position=None, pk=None):
    PACK = pk
    eng = "/engines/engine[%d]/" % idx
    rpm, out = eng + "rpm", []
    if kind == "piston":
        out.append(_fx("crank", "start-%d" % idx, "once", PACK + "piston-start.wav",
                       _cond(eng + "cranking"), position=position))
        out.append(_fx("engine", "idle-%d" % idx, "looped", PACK + "piston-idle.wav", _cond(eng + "running"),
                       _scaled("volume", rpm, -0.0006, 1.45, 0.0, 0.85),
                       _scaled("pitch", rpm, 1 / PISTON_IDLE_RPM, 0, 0.55, 1.6), position))
        out.append(_fx("engine", "cruise-%d" % idx, "looped", PACK + "piston-cruise.wav", _cond(eng + "running"),
                       _scaled("volume", rpm, 0.0005, -0.35, 0.0, 1.0),
                       _scaled("pitch", rpm, 1 / PISTON_CRUISE_RPM, 0, 0.4, 1.35), position))
    elif kind == "turboprop":
        # PT6 whine barely changes pitch with prop rpm; gas-generator spool-up is in the volume
        out.append(_fx("engine", "turboprop-%d" % idx, "looped", PACK + "turboprop.wav",
                       _above(rpm, 60),        # some FDMs model a turboprop without a "running" flag
                       _scaled("volume", rpm, 0.00035, 0.25, 0.25, 1.0),
                       _scaled("pitch", rpm, 0.00018, 0.66, 0.75, 1.1), position))
    elif kind == "turbojet":
        out.append(_fx("engine", "turbojet-%d" % idx, "looped", PACK + "turbojet.wav",
                       _above(eng + "n1", 5),
                       _scaled("volume", eng + "n1", 0.012, -0.1, 0.0, 1.0),
                       _scaled("pitch", eng + "n1", 0.009, 0.25, 0.5, 1.2), position))
    return out


def extras():
    """Wind and ground roll, from FlightGear's own sound set (these files load in AeonWave)."""
    wind = _fx("wind", "wind", "looped", "Sounds/wind.wav", _cond("/sim/current-view/internal"),
               _scaled("volume", "/velocities/airspeed-kt", 0.004, 0, 0, 0.6),
               _scaled("pitch", "/velocities/airspeed-kt", 0.002, 0.8, 0.8, 1.4))
    roll = _fx("rumble", "roll", "looped", "Sounds/rumble.wav", _cond("/gear/gear[0]/wow"),
               _scaled("volume", "/velocities/groundspeed-kt", 0.015, 0, 0, 0.7),
               _scaled("pitch", "/velocities/groundspeed-kt", 0.01, 0.6, 0.6, 1.3))
    return [wind, roll]


def gear_horn_fx(prop, pk):
    """Gear-up warning horn (Sounds/gear-horn.wav, 90 beeps a minute, see make_horn.py).
    Plays while the FDM's horn property is on; heard in the cockpit only, like the real one."""
    c = ET.Element("condition")
    a = ET.SubElement(c, "and")
    ET.SubElement(a, "property").text = "/sim/current-view/internal"
    g = ET.SubElement(a, "greater-than")
    ET.SubElement(g, "property").text = prop
    ET.SubElement(g, "value").text = "0.5"
    e = _fx("gear-horn", "gear-warning-horn", "looped", pk + "gear-horn.wav", c)
    v = ET.SubElement(e, "volume"); ET.SubElement(v, "factor").text = "0.7"
    return e


# Planes whose FDM has a gear-up horn property but whose base sound file has no horn.
# PA28: the Arrow's JSBSim gear system (fleet-round/src/pa28r-gear.xml) sets
# systems/gear/warning-horn; FlightGear's PA28 sound.xml (the base) has no gear horn.
GEAR_HORNS = {"PA28": "/fdm/jsbsim/systems/gear/warning-horn"}


def _engine_index(fx):
    m = re.search(r"/engines/engine(?:\[(\d+)\])?/", ET.tostring(fx, encoding="unicode"))
    return int(m.group(1) or 0) if m else None


# Two stock sounds that play when they shouldn't (Dec 24 2026, the user: a constant white noise on the ground
# with the ambient sound off, gone with all sound off):
# - wind with a floor (<min>) plays airflow noise at 0 kt, outside the plane too; real airflow noise is
#   nothing at rest, so the floor goes and the volume still follows airspeed;
# - the avionics cooling fan (FlightGear's PA28 "avfan") plays at up to 0.1, about 20 dB under the engine
#   loop at full power (some 72 dBA), and outside the plane as loud as inside. No measured figure for the
#   Piper avionics blower (P/N 104423-800) was found (searched Dec 24 2026). The nearest real figure is a
#   comparable 24 V avionics-size blower's datasheet: Delta BFB0524HH, 45.0 dB(A) (delta-fan.com). So the
#   fan peaks at 45 dBA on the same scale as the engine loop at 92 dBA (gain 10^((45-92)/20) = 0.0045), is
#   heard in the cockpit view only, and a measurement in a real Warrior would replace this.
AVFAN_DBA = 45.0                 # Delta BFB0524HH datasheet, 24 V blower (stand-in for the Piper part)
ENGINE_LOOP_DBA = 92.0           # the level gain 1.0 stands for, as in mga-ambient's REF_DBA
AVFAN_MAX = round(10 ** ((AVFAN_DBA - ENGINE_LOOP_DBA) / 20), 4)


def tidy_fx(fx):
    """Fix the two stock sounds above in place; returns a word for what was changed, or None."""
    name = (fx.findtext("name") or fx.tag).strip().lower()
    if fx.tag == "wind" or name == "wind":
        mn = fx.find("volume/min")
        if mn is not None and float(mn.text or 0) > 0:
            mn.text = "0"
            return "wind silent at rest"
    if fx.tag == "avfan" or name == "avfan":
        vol = fx.find("volume")
        if vol is not None and vol.find("max") is not None and float(vol.findtext("max")) > AVFAN_MAX:
            old = float(vol.findtext("max"))
            vol.find("max").text = str(AVFAN_MAX)
            if vol.find("factor") is not None:
                vol.find("factor").text = "%.6g" % (float(vol.findtext("factor")) * AVFAN_MAX / old)
        prop = fx.find("property")
        if prop is not None or fx.find("condition") is None:
            c = ET.Element("condition"); a = ET.SubElement(c, "and")
            ET.SubElement(a, "property").text = "/sim/current-view/internal"
            src = prop.text.strip() if prop is not None else fx.findtext("volume/property", "").strip()
            g = ET.SubElement(a, "greater-than"); ET.SubElement(g, "property").text = src
            ET.SubElement(g, "value").text = "0.001"
            if prop is not None:
                fx.remove(prop)
            fx.append(c)
        return "avionics fan in the cabin only, at a cabin level"
    return None


def _keep_base(base, base_dir, drop):
    """Load a plane's own sound file, minus the engine samples in `drop`.
    Returns (root, fx element, {engine index: <position> of a dropped engine sample})."""
    positions = {}
    root = ET.parse(base).getroot()
    fxroot = root.find("fx")
    for fx in list(fxroot):
        path = (fx.findtext("path") or "").strip()
        if path and not path.startswith(("Aircraft/", "Sounds/")) and base_dir:
            fx.find("path").text = base_dir.rstrip("/") + "/" + path       # make relative paths absolute
        if fx.find("property") is None and fx.find("condition") is None and fx.find("volume/property") is not None:
            # FlightGear 2024 reports a sound with neither as misconfigured (a pop-up error):
            # play it while its own volume property is above zero, which is what it meant
            fx.append(_above(fx.find("volume/property").text.strip(), 0.001))
        if any(d.lower() in path.lower() for d in drop):
            _remember_position(fx, positions)
            fxroot.remove(fx)
            continue
        tidy_fx(fx)
    return root, fxroot, positions


def _remember_position(fx, positions):
    i = _engine_index(fx)
    if i is not None and fx.find("position") is not None and i not in positions:
        positions[i] = fx.find("position")


def sound_xml(engines, base=None, base_dir=None, drop=(), d=None, horn=None):
    if base:
        root, fxroot, positions = _keep_base(base, base_dir, drop)
    else:
        positions = {}
        root = ET.Element("PropertyList"); fxroot = ET.SubElement(root, "fx")
        for e in extras():
            fxroot.append(e)
    for idx, kind in engines:
        for e in engine_fx(idx, kind, positions.get(idx), pack(d)):
            fxroot.append(e)
    if horn:
        fxroot.append(gear_horn_fx(horn, pack(d)))
    ET.indent(root, space="  ")
    return '<?xml version="1.0"?>\n<!-- Generated by fgfs-mga aircraft/real-sounds/src/gen_sounds.py.\n' \
           '     Engine sounds are real recordings; sources and licenses in Sounds/real/CREDITS.md. -->\n' \
           + ET.tostring(root, encoding="unicode") + "\n"


def lengthen_short(xml_text, acroot, fgroot, d):
    """Repoint every WAV under MIN_DATA_BYTES to a lengthened copy in <dir>/Sounds/real/aax/."""
    def resolve(p):
        if p.startswith("Aircraft/"):
            return os.path.join(acroot, p[len("Aircraft/"):])
        return os.path.join(fgroot, p)
    root = ET.fromstring(xml_text)
    done = {}
    for fx in root.iter():
        pe = fx.find("path")
        if pe is None or not (pe.text or "").strip().endswith(".wav"):
            continue
        p = pe.text.strip(); f = resolve(p)
        if not os.path.isfile(f):
            continue
        with wave.open(f) as w:
            prm = w.getparams(); data = w.readframes(prm.nframes)
        if prm.nframes <= 0 or not data:
            raise ValueError("cannot lengthen empty WAV referenced by sound XML: %s" % f)
        if len(data) != prm.nframes * prm.nchannels * prm.sampwidth:
            raise ValueError("truncated WAV data referenced by sound XML: %s" % f)
        if len(data) >= MIN_DATA_BYTES:
            continue
        name = re.sub(r"[^A-Za-z0-9_.-]", "_", p.replace("Aircraft/", "").replace("/", "_"))
        dst = os.path.join(acroot, d, "Sounds", "real", "aax", name)
        if p not in done:
            looped = (fx.findtext("mode") or "").strip() == "looped"
            frame = prm.sampwidth * prm.nchannels
            if looped:
                out = data * (-(-MIN_DATA_BYTES // max(len(data), 1)))
            else:
                sil = (b"\x80" if prm.sampwidth == 1 else b"\x00") * frame
                out = data + sil * (-(-(MIN_DATA_BYTES - len(data)) // frame))
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            with wave.open(dst, "wb") as o:
                o.setparams(prm); o.writeframes(out)
            done[p] = pack(d) + "aax/" + name
        pe.text = done[p]
    return '<?xml version="1.0"?>\n' + ET.tostring(root, encoding="unicode") + "\n", sorted(done)


# dir, sound file to write, engines, base sound file (Aircraft/... or None), engine samples to drop
FLEET = [
    ("Cosmic-AT502B", "at502b-sound.xml", [(0, "turboprop")], None, ()),
    ("Cosmic-AT802", "at802-sound.xml", [(0, "turboprop")], None, ()),
    ("Cosmic-Citabria", "citabria-sound.xml", [(0, "piston")], None, ()),
    ("Cosmic-Decathlon", "decathlon-sound.xml", [(0, "piston")], None, ()),
    ("PA28", "PA28R-201-sound.xml", [(0, "piston")], "Aircraft/PA28/Sounds/sound.xml",
     ("engine.wav", "engine-idle", "engine-start", "engine-crank")),
    # the Warriors keep their own engine sounds; only the stock wind and avionics fan are tidied (tidy_fx)
    ("PA28", "PA28-161-sound.xml", [], "Aircraft/PA28/Sounds/sound.xml", ()),
    ("SenecaII", "PA44-180-sound.xml", [(0, "piston"), (1, "piston")], "Aircraft/SenecaII/SenecaII-Sound.xml",
     ("wasp.wav", "cranking.wav", "engstart.wav", "coughing.wav")),
    ("Cessna337", "Cessna337-real-sound.xml", [(0, "piston"), (1, "piston")], "Aircraft/Cessna337/Cessna337-sound.xml",
     ("Engine_Continental", "cranking.wav", "engstart.wav", "coughing.wav")),
]


def set_sound_path(set_text, path):
    """Point a -set.xml at a sound file: replace <sim><sound><path>, or add one after <sim>."""
    block = "<sound>\n\t\t\t<path>%s</path>\n\t\t</sound>" % path
    if re.search(r"<sound>\s*<path>[^<]*</path>\s*</sound>", set_text):
        return re.sub(r"<sound>\s*<path>[^<]*</path>\s*</sound>", block.replace("\\", "\\\\"), set_text, count=1)
    return re.sub(r"(<sim>)", r"\1\n\t\t" + block.replace("\\", "\\\\"), set_text, count=1)


def main():
    if sys.argv[1] == "set":            # gen_sounds.py set SETFILE Aircraft/.../x-sound.xml
        f, path = sys.argv[2], sys.argv[3]
        t = open(f).read(); t2 = set_sound_path(t, path)
        if t2 != t:
            open(f, "w").write(t2); print("sound path set:", f)
        return
    acroot = sys.argv[1]
    fgroot = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser("~/.fgfs/fgdata_2024_1")
    for d, name, engines, base, drop in FLEET:
        if not os.path.isdir(os.path.join(acroot, d)):
            print("skip %s (not installed)" % d); continue
        bf = os.path.join(acroot, base[len("Aircraft/"):]) if base else None
        bdir = os.path.dirname(base) if base else None
        txt = sound_xml(engines, bf, bdir, drop, d, GEAR_HORNS.get(d) if engines else None)
        txt, fixed = lengthen_short(txt, acroot, fgroot, d)
        out = os.path.join(acroot, d, name)
        try:
            same = open(out).read() == txt
        except OSError:
            same = False
        if same:
            print("%s/%s already up to date" % (d, name))
            continue
        open(out, "w").write(txt)
        print("wrote %s/%s  engines %s  lengthened %s" % (d, name, engines, fixed or "-"))


if __name__ == "__main__":
    main()
