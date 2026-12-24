# mga-seasons: the red nose. On December 24 (sim local date) a red landing light glows on the nose
# of whatever you fly, with a soft red beam while the landing light is on. Every real light stays as
# the aircraft has it. Seasons > Red nose on / off turns it off for good (saved). The sim clock is
# looked at every few seconds, so setting the date in Time Settings brings it or takes it away.
# GPL-2.0-or-later (fgfs-mga).

var rootN = props.globals.getNode("/sim/mga-seasons/red-nose", 1);
var model = nil;
var timer = nil;
var basePath = "";

var DAYS_IN = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
# sim local [month, day] from FlightGear's UTC date and /sim/time/local-offset
var localDate = func(y, m, d, utcDaySec, offset) {
    var t = utcDaySec + offset;
    var dim = func(mm) { mm == 2 and math.mod(y, 4) == 0 and (math.mod(y, 100) != 0 or math.mod(y, 400) == 0) ? 29 : DAYS_IN[mm - 1] };
    if (t < 0) {
        d -= 1;
        if (d < 1) { m -= 1; if (m < 1) m = 12; d = dim(m); }
    } elsif (t >= 86400) {
        d += 1;
        if (d > dim(m)) { d = 1; m += 1; if (m > 12) m = 1; }
    }
    return [m, d];
};
var isChristmasEve = func(m, d) { m == 12 and d == 24 };

# Where the nose is, in the aircraft model's axes (x aft, y right, z up), from the pilot view
# (x right, y up, z aft): a little ahead of and below the eye. ahead-m and below-m change it.
var nosePos = func {
    var vx = getprop("/sim/view[0]/config/x-offset-m") or 0;
    var vy = getprop("/sim/view[0]/config/y-offset-m") or 0;
    var vz = getprop("/sim/view[0]/config/z-offset-m") or 0;
    var ahead = rootN.getValue("ahead-m"); if (ahead == nil) ahead = 2.25;   # set on the Warrior: the lower cowl, beside its landing light
    var below = rootN.getValue("below-m"); if (below == nil) below = 0.80;
    return [vz - ahead, 0 * vx, vy - below];
};

# The landing light switch: aircraft use /controls/lighting/landing-light or landing-lights. Some
# (the PA28 among them) have their own singular one while FlightGear keeps the plural one true, so
# the singular one wins where the aircraft has it.
var switchPath = func {
    if (props.globals.getNode("/controls/lighting/landing-light") != nil) return "/controls/lighting/landing-light";
    return "/controls/lighting/landing-lights";
};

var show = func {
    if (model != nil) return;
    var b = rootN.getNode("beam", 1);
    b.unalias();
    b.alias(switchPath());
    var p = nosePos();
    rootN.setValue("x-m", p[0]); rootN.setValue("y-m", p[1]); rootN.setValue("z-m", p[2]);
    var n = props.Node.new({path: basePath ~ "/Models/red-nose.xml", name: "mga-seasons red nose",
        "latitude-deg-prop": "/position/latitude-deg", "longitude-deg-prop": "/position/longitude-deg",
        "elevation-ft-prop": "/position/altitude-ft", "heading-deg-prop": "/orientation/heading-deg",
        "pitch-deg-prop": "/orientation/pitch-deg", "roll-deg-prop": "/orientation/roll-deg"});
    fgcommand("add-model", n);
    model = props.globals.getNode(n.getNode("property").getValue());
    rootN.setBoolValue("showing", 1);
    logprint(LOG_INFO, "mga-seasons: red nose on (December 24), at ", sprintf("%.2f %.2f %.2f", p[0], p[1], p[2]));
};
var hide = func {
    if (model == nil) return;
    model.remove(); model = nil;
    rootN.setBoolValue("showing", 0);
    logprint(LOG_INFO, "mga-seasons: red nose off");
};

var check = func {
    var on = rootN.getValue("enabled");
    if (on == nil) on = 1;
    var md = localDate(getprop("/sim/time/utc/year") or 2000, getprop("/sim/time/utc/month") or 1,
                       getprop("/sim/time/utc/day") or 1, getprop("/sim/time/utc/day-seconds") or 0,
                       getprop("/sim/time/local-offset") or 0);
    if (on and isChristmasEve(md[0], md[1])) show(); else hide();
};

var toggle = func {
    var on = rootN.getValue("enabled");
    rootN.setBoolValue("enabled", !(on == nil or on));
    check();
    gui.popupTip(rootN.getBoolValue("enabled") ? "Red nose on (it shows on December 24)" : "Red nose off", 4);
};

var init = func(path) {
    basePath = path;
    rootN.getNode("enabled", 1).setAttribute("userarchive", 1);   # the switch is kept between flights
    timer = maketimer(3, check);
    timer.simulatedTime = 0;
    timer.start();
    check();
};
