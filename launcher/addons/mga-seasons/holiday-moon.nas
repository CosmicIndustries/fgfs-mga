# mga-seasons: holiday moons. On a holiday (sim local date) the moon wears a costume: a jack-o'-
# lantern on Halloween, a Christmas ornament on December 24 and 25, an egg on Easter Sunday, a heart
# on Valentine's Day, a shamrock on St. Patrick's Day and a disco ball on New Year's Eve and Day.
# GPL-2.0-or-later (fgfs-mga).
#
# FlightGear draws the moon itself from a texture it loads once, so the costume is a model kept in
# the moon's direction (FlightGear's own /ephemeris/moon/local vector) 2 km from your eye every
# frame, a little bigger than the moon so it covers it (where FlightGear draws it). It shows only while the moon is up and no
# broken or overcast layer sits above you (you couldn't see the moon). Seasons > Holiday moon on /
# off turns it off for good (saved). /sim/mga-seasons/holiday-moon/test-holiday forces one.

var rootN = props.globals.getNode("/sim/mga-seasons/holiday-moon", 1);
var RANGE_M = 2000;          # matches tools/make_holiday_moons.py
var basePath = "";
var model = nil;
var showing = "";
var frame = nil;
var timer = nil;

var DAYS_IN = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
var localDate = func(y, m, d, utcDaySec, offset) {
    var t = utcDaySec + offset;
    var dim = func(mm) { mm == 2 and math.mod(y, 4) == 0 and (math.mod(y, 100) != 0 or math.mod(y, 400) == 0) ? 29 : DAYS_IN[mm - 1] };
    if (t < 0) {
        d -= 1;
        if (d < 1) { m -= 1; if (m < 1) { m = 12; y -= 1; } d = dim(m); }
    } elsif (t >= 86400) {
        d += 1;
        if (d > dim(m)) { d = 1; m += 1; if (m > 12) { m = 1; y += 1; } }
    }
    return [y, m, d];
};
# Easter Sunday (Gregorian), the anonymous Gregorian algorithm: [month, day]
var easter = func(y) {
    var a = math.mod(y, 19); var b = int(y / 100); var c = math.mod(y, 100);
    var d = int(b / 4); var e = math.mod(b, 4); var f = int((b + 8) / 25); var g = int((b - f + 1) / 3);
    var h = math.mod(19 * a + b - d - g + 15, 30); var i = int(c / 4); var k = math.mod(c, 4);
    var l = math.mod(32 + 2 * e + 2 * i - h - k, 7); var m = int((a + 11 * h + 22 * l) / 451);
    var mo = int((h + l - 7 * m + 114) / 31); var da = math.mod(h + l - 7 * m + 114, 31) + 1;
    return [mo, da];
};
var holidayFor = func(y, m, d) {
    if (m == 10 and d == 31) return "pumpkin";
    if (m == 12 and (d == 24 or d == 25)) return "ornament";
    if ((m == 12 and d == 31) or (m == 1 and d == 1)) return "disco-ball";
    if (m == 2 and d == 14) return "heart";
    if (m == 3 and d == 17) return "shamrock";
    var e = easter(y);
    if (m == e[0] and d == e[1]) return "egg";
    return "";
};
var today = func {
    var t = rootN.getValue("test-holiday");
    if (t != nil and t != "") return t;
    var ymd = localDate(getprop("/sim/time/utc/year") or 2000, getprop("/sim/time/utc/month") or 1,
                        getprop("/sim/time/utc/day") or 1, getprop("/sim/time/utc/day-seconds") or 0,
                        getprop("/sim/time/local-offset") or 0);
    return holidayFor(ymd[0], ymd[1], ymd[2]);
};

# Where FlightGear draws the moon, worked out the way its sky does it (simgear SGSky::reposition and
# SGMoon::reposition): the moon's geocentric RA and declination, a rendered distance of
# 40000 * (r / a) * factor units with the Earth 40000 / a units in radius (a = 60.2666 Earth radii),
# and the viewer moved off the Earth's centre in the moon's frame before the declination turn. That is
# the real parallax only for a moon on the equator; at the moon's high or low declinations FlightGear
# puts it up to about half a degree from where it really is, so the costume follows FlightGear, not
# the true sky. `moon-dist-power` is how many times FlightGear scales the distance by r / a: 2 with
# fgfs-mga's flightgear-sky-sun-moon-distance.patch (it multiplies by r / a again on top of
# simgear's own), 1 for a stock FlightGear.
var MOON_A = 60.2666;        # the moon's semi-major axis in Earth radii (simgear)
var BARE = 40000.0;          # FlightGear's rendered moon distance unit (renderer.cxx)
var moonVec = func [getprop("/ephemeris/moon/local/x") or 0, getprop("/ephemeris/moon/local/y") or 0, getprop("/ephemeris/moon/local/z") or 0];
var moonDir = func(eye) {     # unit vector from the eye to the drawn moon (ECEF)
    var xe = getprop("/ephemeris/moon/xg") or 0; var ye = getprop("/ephemeris/moon/ye") or 0;
    var ze = getprop("/ephemeris/moon/ze") or 0;
    var r = math.sqrt(xe * xe + ye * ye + ze * ze);
    var mv = moonVec();
    if (r < 50 or r > 70) {   # no ephemeris yet: the geocentric direction
        var n = math.sqrt(mv[0] * mv[0] + mv[1] * mv[1] + mv[2] * mv[2]) or 1;
        return [mv[0] / n, mv[1] / n, mv[2] / n];
    }
    var ra = math.atan2(ye, xe); var dec = math.atan2(ze, math.sqrt(xe * xe + ye * ye));
    var k = r / MOON_A;
    var pw = rootN.getValue("moon-dist-power"); if (pw == nil) pw = 2;
    var dist = BARE * k * ((pw >= 2 and k > 0.85 and k < 1.15) ? k : 1);
    var er = BARE / MOON_A;
    var lat = eye.lat() * D2R; var vr = (1 + eye.alt() / 6371000.0) * er;
    var mlon = math.atan2(mv[1], mv[0]);           # the moon's longitude in the Earth frame = RA - GST
    var lha = eye.lon() * D2R - mlon;               # its local hour angle
    var p = [-vr * math.cos(lat) * math.sin(-lha), dist - vr * math.cos(lat) * math.cos(lha), -vr * math.sin(lat)];
    var cd = math.cos(dec); var sd = math.sin(dec);
    p = [p[0], p[1] * cd - p[2] * sd, p[1] * sd + p[2] * cd];
    var a = mlon - math.pi / 2; var ca = math.cos(a); var sa = math.sin(a);
    p = [p[0] * ca - p[1] * sa, p[0] * sa + p[1] * ca, p[2]];
    var n = math.sqrt(p[0] * p[0] + p[1] * p[1] + p[2] * p[2]);
    return [p[0] / n, p[1] / n, p[2] / n];
};
# the moon's height above the horizon from the eye, degrees
var moonElev = func(eye) {
    var md = moonDir(eye);
    var n = math.sqrt(eye.x() * eye.x() + eye.y() * eye.y() + eye.z() * eye.z());
    if (n == 0) return -90;
    return math.asin((md[0] * eye.x() + md[1] * eye.y() + md[2] * eye.z()) / n) * R2D;
};
# a broken or overcast layer above you hides the moon
var cloudAbove = func(eyeFt) {
    foreach (var l; props.globals.getNode("/environment/clouds", 1).getChildren("layer")) {
        var cov = l.getValue("coverage") or "";
        var el = l.getValue("elevation-ft") or -9999;
        if ((cov == "broken" or cov == "overcast") and el > eyeFt) return 1;
    }
    return 0;
};

var moonReady = func { var mv = moonVec(); var n = mv[0] * mv[0] + mv[1] * mv[1] + mv[2] * mv[2]; n > 0.8 and n < 1.2 };
var place = func {
    if (!moonReady()) return 0;
    var eye = geo.viewer_position();
    var md = moonDir(eye);
    var c = geo.Coord.new().set_xyz(eye.x() + RANGE_M * md[0], eye.y() + RANGE_M * md[1], eye.z() + RANGE_M * md[2]);
    rootN.setDoubleValue("lat-deg", c.lat());
    rootN.setDoubleValue("lon-deg", c.lon());
    rootN.setDoubleValue("alt-ft", c.alt() * M2FT);
    # the face (-x) toward the eye: heading back along the line of sight, nose down by the elevation
    rootN.setDoubleValue("hdg-deg", geo.normdeg(eye.course_to(c) + 180));
    rootN.setDoubleValue("pitch-deg", -moonElev(eye));
    return 1;
};

var show = func(name) {
    if (showing == name) return;
    hide();
    if (!place()) return;
    var n = props.Node.new({path: basePath ~ "/Models/moon-" ~ name ~ ".ac", name: "mga-seasons holiday moon",
        "latitude-deg-prop": rootN.getPath() ~ "/lat-deg", "longitude-deg-prop": rootN.getPath() ~ "/lon-deg",
        "elevation-ft-prop": rootN.getPath() ~ "/alt-ft", "heading-deg-prop": rootN.getPath() ~ "/hdg-deg",
        "pitch-deg-prop": rootN.getPath() ~ "/pitch-deg"});
    fgcommand("add-model", n);
    model = props.globals.getNode(n.getNode("property").getValue());
    showing = name;
    rootN.setValue("showing", name);
    frame.start();
    logprint(LOG_INFO, "mga-seasons: holiday moon: ", name);
};
var hide = func {
    if (frame != nil) frame.stop();
    if (model != nil) { model.remove(); model = nil; }
    if (showing != "") logprint(LOG_INFO, "mga-seasons: holiday moon off");
    showing = "";
    rootN.setValue("showing", "");
};

var check = func {
    var on = rootN.getValue("enabled");
    if (on == nil) on = 1;
    var name = on ? today() : "";
    var eye = geo.viewer_position();
    var up = moonElev(eye);
    rootN.setDoubleValue("moon-elev-deg", up);
    if (name == "" or !moonReady() or up < -1 or cloudAbove(eye.alt() * M2FT)) hide(); else show(name);
};

var toggle = func {
    var on = rootN.getValue("enabled");
    rootN.setBoolValue("enabled", !(on == nil or on));
    check();
    gui.popupTip(rootN.getBoolValue("enabled") ? "Holiday moon on (Halloween, Christmas, Easter and more)" : "Holiday moon off", 4);
};

var init = func(path) {
    basePath = path;
    rootN.getNode("enabled", 1).setAttribute("userarchive", 1);
    frame = maketimer(0, func place());      # every frame, so it stays on the moon as you move
    frame.simulatedTime = 0;
    timer = maketimer(3, check);
    timer.simulatedTime = 0;
    timer.start();
    check();
};
