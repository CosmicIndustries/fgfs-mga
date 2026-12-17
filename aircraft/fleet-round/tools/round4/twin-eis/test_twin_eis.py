#!/usr/bin/env python3
"""Static checks for the two-engine FG1000 engine strip (Seminole G1000 NXi variant), 2026-12-17.

Run from any directory:
    python3 aircraft/fleet-round/tools/round4/twin-eis/test_twin_eis.py
If a SimGear Nasal parse checker is given in NASAL_CHECK (see launcher/addons/tests/nasal-check.c on the
fdlas-phase1 branch), the Nasal files are also parsed with SimGear's own parser.
"""
import os
import re
import subprocess
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[5]
FLEET = ROOT / "aircraft/fleet-round"
SRC = FLEET / "src/twin-eis"
BUILT = FLEET / "built/SenecaII/Models/Cosmic-TwinEIS"
GLASS_SRC = FLEET / "tools/round3/g500/glass.nas"
GLASS_COPIES = [FLEET / "built/PA28/Models/Cosmic-G500/glass.nas",
                FLEET / "built/SenecaII/Models/Cosmic-G500/glass.nas"]
NXI_SET = FLEET / "built/SenecaII/PA44-180-nxi-set.xml"
NXI_MODEL = FLEET / "built/SenecaII/Models/PA44-180-nxi.xml"
LAUNCHER = ROOT / "launcher/src/fgfs-mga"
FILES = ["CosmicTwinEIS.nas", "CosmicTwinEISPublisher.nas", "CosmicTwinEISConfig-PA44.nas", "EIS-CosmicTwin.svg"]
failures = 0


def require(condition, message):
    global failures
    print(("PASS: " if condition else "FAIL: ") + message)
    if not condition:
        failures += 1


for name in FILES:
    require((SRC / name).exists() and (BUILT / name).exists(), f"{name} is in src/twin-eis and the built Seminole")
    if (SRC / name).exists() and (BUILT / name).exists():
        require((SRC / name).read_bytes() == (BUILT / name).read_bytes(), f"source and built {name} are identical")

glass = GLASS_SRC.read_text(encoding="utf-8")
for copy in GLASS_COPIES:
    require(copy.read_text(encoding="utf-8") == glass, f"{copy.relative_to(ROOT)} matches tools/round3/g500/glass.nas")

# Loader order: base-class styles before the page; stock one-engine feed stopped before the twin feed starts;
# FG1000 created with the twin page class.
order = ["EIS/EISStyles.nas", "EIS/EISOptions.nas", 'getprop("/cosmic/glass/eis-config")', "CosmicTwinEIS.nas",
         "CosmicTwinEISPublisher.nas", "ic.GenericEISPublisherInstance.stop()", "cosmic_twin_eis_publisher.start()",
         "getOrCreateInstance(fg1000.CosmicTwinEIS"]
pos = [glass.find(s) for s in order]
require(all(p >= 0 for p in pos) and pos == sorted(pos), "glass.nas loads the twin strip pieces in order")
require(glass.find('var twin_eis = (getprop("/cosmic/glass/eis") == "twin");') < glass.find("ic.start();"),
        "twin aircraft skip the PA-28 publisher swap before the interfaces start")
require("if (getprop(\"/cosmic/glass/mfd\") and !twin_eis)" in glass, "PA-28 publisher swap is for one-engine MFDs only")

cfg = (SRC / "CosmicTwinEISConfig-PA44.nas").read_text(encoding="utf-8")
props = re.findall(r'^\s+(\w+)\s*:\s*"(/[^"]+)"', cfg, re.M)
engine_props = [p for p in props if "%d" in p[1]]
require(len(engine_props) >= 9, "PA-44 config maps at least nine per-engine values with an engine-number slot")
require('AltAmps        : "/systems/electrical/bus[0]/element[%d]/i"' in cfg and "index_offset : { AltAmps : 1 }" in cfg,
        "alternator current reads bus[0] element[1] (left) and element[2] (right), as the Seneca's own ammeters")
require("sign : { AltAmps : -1 }" in cfg, "charging current is shown positive (the electrical model gives it negative)")
scales = re.findall(r'\["(\w+)",\s*"([^"]+)",\s*([-\d.]+),\s*([-\d.]+),\s*"([^"]+)",\s*\[(.*?)\]\],?\n', cfg)
require(len(scales) == 8, "eight scales on the strip")
names = {p[0] for p in engine_props}
for field, label, lo, hi, fmt, bands in scales:
    lo, hi = float(lo), float(hi)
    require(field in names, f"scale {label} reads a configured engine value ({field})")
    require(lo < hi, f"scale {label} has min below max")
    for a, b, colour in re.findall(r'\[([-\d.]+),\s*([-\d.]+),\s*"([gyrw])"\]', bands):
        require(lo <= float(a) < float(b) <= hi, f"scale {label} band {a}-{b} {colour} lies on the scale")
lims = {s[0]: s[5] for s in scales}
require('[2700, 3000, "r"]' in lims["RPM"], "red line at 2700 RPM (O-360-A1H6 maximum)")
require('[0, 25, "r"]' in lims["OilPressurePSI"] and '[100, 120, "r"]' in lims["OilPressurePSI"],
        "oil pressure red below 25 psi and above 100 psi")
require('[245, 260, "r"]' in lims["OilTemperatureF"], "oil temperature red above 245 F")
require('[500, 520, "r"]' in lims["CHTDegF"], "CHT red above 500 F")
require(lims["Man"].strip() == "" and lims["EGTDegF"].strip() == "", "no invented bands for manifold pressure or EGT")

page = (SRC / "CosmicTwinEIS.nas").read_text(encoding="utf-8")
for fn in ("engineMenu", "systemMenu", "leanMenu", "ondisplay", "offdisplay", "updateEngineData", "updateFuelData"):
    require(re.search(r"^\s+%s\s*:\s*func" % fn, page, re.M) is not None, f"twin page has {fn} (other FG1000 pages call it)")
require('engineData[0]["Twin"] == nil' in page, "one-engine records from the stock feed are ignored")
pub = (SRC / "CosmicTwinEISPublisher.nas").read_text(encoding="utf-8")
require("var v = num(node.getValue());" in pub and "if (v == nil) return nil;" in pub,
        "a zero reading stays zero (a stopped engine), only a missing value becomes dashes")
svg = ET.parse(SRC / "EIS-CosmicTwin.svg").getroot()
require(any(e.get("id") == "EISGroup" for e in svg.iter()), "SVG has the EISGroup the FG1000 page device needs")

nxi = ET.parse(NXI_SET).getroot()
require(nxi.get("include") == "PA44-180-set.xml", "NXi set file builds on MGA's Seminole set file")
require(nxi.findtext("./cosmic/glass/mfd") == "true" and nxi.findtext("./cosmic/glass/eis") == "twin",
        "NXi set file turns on the MFD with the twin strip")
require((BUILT / nxi.findtext("./cosmic/glass/eis-config")).exists(), "NXi set file names an existing strip config")
require(nxi.findtext("./sim/model/path") == "Aircraft/SenecaII/Models/PA44-180-nxi.xml", "NXi set file uses the NXi model")
model = ET.parse(NXI_MODEL).getroot()
require(model.get("include") == "PA44-180.xml", "NXi model builds on MGA's Seminole model")
hidden = sorted(int(m.get("n")) for m in model.findall("model") if m.find("condition/false") is not None)
require(hidden == [5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 17, 18, 26, 43, 44, 45, 46],
        "NXi model hides the radio stack and the steam engine gauges only")
mfd = [m for m in model.findall("model") if m.findtext("name") == "CosmicG1000MFD"]
require(len(mfd) == 1 and (FLEET / "built/SenecaII/Models/Cosmic-G500/gdu2-seminole.xml").exists(),
        "NXi model places one MFD bezel")
seminole = ET.parse(FLEET / "built/SenecaII/PA44-180-set.xml").getroot()
require(seminole.findtext("./cosmic/glass/eis") is None, "MGA's G500 Seminole is unchanged (no twin strip)")

launcher = LAUNCHER.read_text(encoding="utf-8")
require('seminole-nxi|pa44-nxi)   echo "SenecaII PA44-180-nxi" ;;' in launcher and " seminole-nxi " in launcher,
        "fgfs-mga knows seminole-nxi")

checker = os.environ.get("NASAL_CHECK")
if checker:
    nasal = [str(SRC / f) for f in FILES if f.endswith(".nas")] + [str(GLASS_SRC)]
    r = subprocess.run([checker] + nasal, capture_output=True, text=True)
    require(r.returncode == 0, "SimGear parses every Nasal file: " + r.stdout.replace("\n", " ").strip())

if failures:
    raise SystemExit(f"{failures} twin EIS check(s) failed")
print("Twin EIS static checks passed.")
