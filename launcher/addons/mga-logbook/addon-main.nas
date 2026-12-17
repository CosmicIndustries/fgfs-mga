# mga-logbook: sets up the FlightGear Logbook add-on (org.flightgear.addons.logbook) for
# MGA student tracking. It changes no logbook data and none of the Logbook's own files.
#
#  Pilot     fgfs-mga --pilot NAME passes --callsign=NAME and /sim/mga-logbook/pilot. The
#            Logbook records the callsign with each flight; this shows its Callsign column.
#  Type      the Logbook files a flight as ga-single, ga-multi, heli, turboprop ... from the
#            aircraft's /sim/tags. Fleet aircraft whose -set.xml has none of the tags it looks
#            at get them here, before the Logbook reads them (2 s after the FDM starts).
#  Home base /sim/mga-logbook/home-base (KEZM by default) is for fgfs-mga logbook's report.
#
# Load it before Logbook (fgfs-mga's ADDONS list does) so the column setting is in place when
# the Logbook builds its window. GPL-2.0-or-later.

var LOGBOOK = "/addons/by-id/org.flightgear.addons.logbook/addon-devel/settings";

# Tags the Logbook decides a type from (nasal/AircraftType.nas, v2.1.0). An aircraft that has
# any of these is left alone.
var DECIDING = ["helicopter", "balloon", "airship", "spaceship", "seaplane", "amphibious",
                "fighter", "interceptor", "combat", "bomber", "tanker", "carrier", "glider",
                "turboprop", "bizjet", "jet", "turbojet", "piston", "propeller"];

var SINGLE = ["piston", "single-engine"];
var TWIN = ["piston", "twin-engine"];
var HELI = ["helicopter", "piston"];
var TPROP = ["turboprop", "single-engine"];

# fgfs-mga's fleet, by /sim/aircraft.
var FLEET = {
    "PA28-161-160": SINGLE, "PA28-181-MGA": SINGLE, "PA28-181-MGA-trainer": SINGLE, "PA28R-201": SINGLE,
    "PA44-180": TWIN, "PA44-180-nxi": TWIN, "SenecaII": TWIN, "Cessna337": TWIN,
    "R22": HELI, "Cabri-G2": HELI, "raven": HELI,
    "citabria": SINGLE, "decathlon": SINGLE, "z50lx": SINGLE, "c182s": SINGLE, "c182rg": SINGLE,
    "PA-18": SINGLE, "Dromader": SINGLE, "G-164": SINGLE, "an2": SINGLE,
    "at502b": TPROP, "at802": TPROP,
};

var addTags = func {
    var id = getprop("/sim/aircraft") or "";
    if (!contains(FLEET, id)) return "";
    var tagsN = props.globals.getNode("/sim/tags", 1);
    foreach (var t; tagsN.getChildren("tag")) {
        var v = t.getValue();
        foreach (var d; DECIDING) if (v == d) return "";
    }
    foreach (var t; FLEET[id]) tagsN.addChild("tag").setValue(t);
    logprint(LOG_INFO, "mga-logbook: ", id, " had no type tags; added ", string.join(" ", FLEET[id]));
    return string.join(" ", FLEET[id]);
};

var main = func(addon) {
    var n = props.globals.getNode("/sim/mga-logbook", 1);
    var pilot = n.getValue("pilot") or "";
    if (n.getValue("home-base") == nil) n.setValue("home-base", "KEZM");
    if (pilot != "") {
        setprop(LOGBOOK ~ "/columns-visible/callsign", 1);
        logprint(LOG_INFO, "mga-logbook: flights log under pilot ", pilot);
    }
    n.setValue("added-tags", addTags());
};
