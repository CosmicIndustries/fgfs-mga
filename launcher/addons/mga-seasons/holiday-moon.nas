# mga-seasons: holiday moons. On a holiday (sim local date) the moon wears a costume. Seasons >
# Holiday moon: Non-denominational (the default) shows Halloween, New Year, Valentine's Day, St
# Patrick's Day and the solstices and equinoxes; Denominational adds Christmas (Gregorian and Julian
# dates), Easter, Pascha, Hanukkah, Eid al-Fitr, Eid al-Adha, Diwali, Lunar New Year, Vesak and Yule.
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
# day number of a Gregorian date (days since 1970-01-01), for date arithmetic
var dayNum = func(y, m, d) {
    if (m <= 2) y -= 1;
    var era = int((y >= 0 ? y : y - 399) / 400); var yoe = y - era * 400;
    var mp = math.mod(m + 9, 12); var doy = int((153 * mp + 2) / 5) + d - 1;
    var doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy;
    return era * 146097 + doe - 719468;
};
# Pascha (Orthodox Easter): the Julian computus, then the Julian date as a day number (Julian
# dates run 13 days behind Gregorian ones from 1900 to 2099)
var paschaDay = func(y) {
    var a = math.mod(y, 4); var b = math.mod(y, 7); var c = math.mod(y, 19);
    var d = math.mod(19 * c + 15, 30); var e = math.mod(2 * a + 4 * b - d + 34, 7);
    var mo = int((d + e + 114) / 31); var da = math.mod(d + e + 114, 31) + 1;
    return dayNum(y, mo, da) + 13;
};

# What each day wears. Non-denominational days are shown in both settings; Denominational adds the
# holy days of several faiths, each on its own calendar's date (data/holiday-dates.xml, written by
# tools/make_holiday_dates.py, with the calendar each date comes from).
var NONDENOM_FIXED = [[10, 31, "pumpkin"], [12, 31, "disco-ball"], [1, 1, "disco-ball"], [2, 14, "heart"], [3, 17, "shamrock"]];
var DENOM_FIXED = [[12, 24, "ornament"], [12, 25, "ornament"],      # Christmas Eve and Day
                   [1, 6, "ornament"], [1, 7, "ornament"]];         # the same on the Julian calendar
var DENOM_TABLE = {"hanukkah": "hanukkiah", "eid-al-fitr": "fanous", "eid-al-adha": "fanous", "diwali": "diya",
                   "lunar-new-year": "red-lantern", "vesak": "lotus"};
# the seasons' turning points, by hemisphere (south of the equator the March equinox is autumn)
var NATURE = {"march-equinox": ["blossom", "maple-leaf"], "june-solstice": ["sunflower", "snowflake"],
              "september-equinox": ["maple-leaf", "blossom"], "december-solstice": ["snowflake", "sunflower"]};
var dates = [];          # [{n: day number, days, kind, sec (or nil)}], from the XML
var loadDates = func(node) {
    dates = [];
    if (node == nil) return;
    foreach (var c; node.getChildren("day")) {
        var ymd = split("-", c.getValue("date") or "");
        if (size(ymd) != 3) continue;
        append(dates, {y: num(ymd[0]), m: num(ymd[1]), d: num(ymd[2]), days: c.getValue("days") or 1,
                       kind: c.getValue("kind") or "", sec: c.getValue("utc-second")});
    }
};
# Every costume for a local date: mode "denominational" or "non-denominational"; south = 1 south of
# the equator; sunDown = 1 after sunset (Hanukkah's candles are lit at nightfall); offset = local
# time offset in seconds (for the instant of a solstice or equinox).
var holidaysFor = func(y, m, d, mode, south, sunDown, offset) {
    var out = [];
    var denom = mode == "denominational";
    var dn = dayNum(y, m, d);
    foreach (var f; NONDENOM_FIXED) if (f[0] == m and f[1] == d) append(out, f[2]);
    foreach (var e; dates) {
        var nat = NATURE[e.kind];
        if (nat != nil) {
            var ld = localDate(e.y, e.m, e.d, e.sec or 0, offset);
            if (dayNum(ld[0], ld[1], ld[2]) != dn) continue;
            var winter = (e.kind == "december-solstice" and !south) or (e.kind == "june-solstice" and south);
            append(out, (denom and winter) ? "wreath" : nat[south ? 1 : 0]);    # Yule on the winter solstice
            continue;
        }
        if (!denom) continue;
        var costume = DENOM_TABLE[e.kind];
        if (costume == nil) continue;
        var k = dn - dayNum(e.y, e.m, e.d);            # 0 = the first day
        if (e.kind == "hanukkah") {
            # the first candle is lit on the evening before the first day; one more each nightfall
            var lit = k + 1 + (sunDown ? 1 : 0);
            if (lit >= 1 and lit <= 8 and k >= -1) append(out, costume ~ "-" ~ lit);
        } elsif (k >= 0 and k < e.days) append(out, costume);
    }
    if (denom) {
        foreach (var f; DENOM_FIXED) if (f[0] == m and f[1] == d) append(out, f[2]);
        var es = easter(y);
        if (es[0] == m and es[1] == d) append(out, "egg");
        if (paschaDay(y) == dn) append(out, "red-egg");
    }
    return out;
};
# One costume: when two days fall together they take turns a minute each.
var pick = func(list, minute) size(list) ? list[math.mod(minute, size(list))] : "";
var today = func {
    var t = rootN.getValue("test-holiday");
    if (t != nil and t != "") return t;
    var off = getprop("/sim/time/local-offset") or 0;
    var ds = getprop("/sim/time/utc/day-seconds") or 0;
    var ymd = localDate(getprop("/sim/time/utc/year") or 2000, getprop("/sim/time/utc/month") or 1,
                        getprop("/sim/time/utc/day") or 1, ds, off);
    var mode = rootN.getValue("mode") or "non-denominational";
    var south = (getprop("/position/latitude-deg") or 0) < 0;
    var sunDown = (getprop("/sim/time/sun-angle-rad") or 0) > 90.833 * D2R;
    var list = holidaysFor(ymd[0], ymd[1], ymd[2], mode, south, sunDown, off);
    rootN.setValue("today", string.join(",", list));
    return pick(list, int(math.mod(ds + off + 86400, 86400) / 60));
};

# Where FlightGear draws the moon, worked out the way its sky does it (simgear SGSky::reposition and
# SGMoon::reposition): the moon's geocentric RA and declination, a rendered distance of
# 40000 * (r / a) units with the Earth 40000 / a units in radius (a = 60.2666 Earth radii), and the
# viewer moved off the Earth's centre. A build with fgfs-mga's moon fixes
# (simgear-sky-moon-place.patch and the current flightgear-sky-sun-moon-distance.patch) sets
# /sim/rendering/mga-sky/moon-true-place and draws the moon where it really is. Older fgfs-mga builds
# scaled the distance by r / a twice and moved the viewer before the declination turn, so the moon
# was drawn up to about half a degree off; without the flag the costume follows that drawn moon.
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
    var fixed = getprop("/sim/rendering/mga-sky/moon-true-place") or 0;
    var dist = BARE * k * ((!fixed and k > 0.85 and k < 1.15) ? k : 1);
    var er = BARE / MOON_A;
    var lat = eye.lat() * D2R; var vr = (1 + eye.alt() / 6371000.0) * er;
    var mlon = math.atan2(mv[1], mv[0]);           # the moon's longitude in the Earth frame = RA - GST
    var lha = eye.lon() * D2R - mlon;               # its local hour angle
    var cd = math.cos(dec); var sd = math.sin(dec);
    var y0 = vr * math.cos(lat) * math.cos(lha); var z0 = vr * math.sin(lat);
    if (fixed) { var y1 = y0 * cd + z0 * sd; z0 = -y0 * sd + z0 * cd; y0 = y1; }   # in the moon's frame
    var p = [-vr * math.cos(lat) * math.sin(-lha), dist - y0, -z0];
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

var TIPS = {"non-denominational": "Holiday moon: Non-denominational (Halloween, New Year, Valentine's, St Patrick's, solstices and equinoxes)",
            "denominational": "Holiday moon: Denominational (adds Christmas, Easter, Pascha, Hanukkah, Eid, Diwali, Lunar New Year, Vesak, Yule)"};
var setMode = func(mode) {
    rootN.setBoolValue("enabled", 1);
    rootN.setValue("mode", mode);
    check();
    gui.popupTip(TIPS[mode], 5);
};
var off = func {
    rootN.setBoolValue("enabled", 0);
    check();
    gui.popupTip("Holiday moon off", 4);
};
var toggle = func {           # kept for older menus and key bindings
    var on = rootN.getValue("enabled");
    if (on == nil or on) off(); else setMode(rootN.getValue("mode") or "non-denominational");
};

var init = func(path) {
    basePath = path;
    rootN.getNode("enabled", 1).setAttribute("userarchive", 1);
    var mn = rootN.getNode("mode", 1);
    if ((mn.getValue() or "") == "") mn.setValue("non-denominational");
    mn.setAttribute("userarchive", 1);
    var dn = rootN.getNode("dates", 1);
    if (dn.getNode("day") == nil) {
        var f = path ~ "/data/holiday-dates.xml";
        if (io.stat(f) != nil) io.read_properties(f, dn);
        else logprint(LOG_WARN, "mga-seasons: holiday moon: no ", f, "; only the fixed days and Easter");
    }
    loadDates(dn);
    logprint(LOG_INFO, "mga-seasons: holiday moon: ", size(dates), " dated days loaded, mode ", mn.getValue());
    frame = maketimer(0, func place());      # every frame, so it stays on the moon as you move
    frame.simulatedTime = 0;
    timer = maketimer(3, check);
    timer.simulatedTime = 0;
    timer.start();
    check();
};
