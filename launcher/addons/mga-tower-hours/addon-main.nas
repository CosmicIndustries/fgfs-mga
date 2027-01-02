# mga-tower-hours: part-time control towers keep their real hours (fgfs-mga, GPL-2.0-or-later).
#
# Red Griffin ATC answers as the tower at any hour. A part-time tower is a closed tower outside its
# published hours: its frequency is then the CTAF, pilots announce themselves and nobody gives a
# clearance. This add-on works out the local time at the field from the sim clock (so --timeofday
# and --start-date-* count), and while a tower in TOWERS is closed it answers a Red Griffin call made
# on that tower's or ground's frequency with the CTAF note instead of letting Red Griffin clear you.
# It also says when the tower opens or closes during a flight. Red Griffin's files are not changed;
# its pilotRequest() is wrapped at run time. Off with --prop:/sim/mga-tower-hours/enabled=false.

# ---------------------------------------------------------------- clock (pure; tests/tower-hours-test.nas)
var imod = func(a, b) { var r = a - b * math.floor(a / b); return r; };

# days since 1970-01-01 in the Gregorian calendar
var dayNum = func(y, m, d) {
    if (m <= 2) y -= 1;
    var era = math.floor(y / 400);
    var yoe = y - era * 400;
    var mp = m > 2 ? m - 3 : m + 9;
    var doy = math.floor((153 * mp + 2) / 5) + d - 1;
    var doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy;
    return era * 146097 + doe - 719468;
};
var weekdayOf = func(days) imod(days + 4, 7);   # 0 = Sunday (1970-01-01 was a Thursday)

var nthSunday = func(y, m, n) {
    var d1 = dayNum(y, m, 1);
    return d1 + imod(7 - weekdayOf(d1), 7) + 7 * (n - 1);
};
# US daylight saving time (since 2007): from the second Sunday of March at 02:00 standard time to the
# first Sunday of November at 02:00 daylight time. utcMin = minutes since 1970-01-01 00:00 UTC.
var usDst = func(y, utcMin, stdH) {
    var start = nthSunday(y, 3, 2) * 1440 + (2 - stdH) * 60;
    var end = nthSunday(y, 11, 1) * 1440 + (2 - stdH - 1) * 60;
    return utcMin >= start and utcMin < end;
};
# [weekday (0 Sunday), minute of the local day, UTC offset in hours] at a field
var localTime = func(y, mo, d, h, mi, stdH, dst) {
    var utcMin = dayNum(y, mo, d) * 1440 + h * 60 + mi;
    var off = stdH + ((dst and usDst(y, utcMin, stdH)) ? 1 : 0);
    var loc = utcMin + off * 60;
    var day = math.floor(loc / 1440);
    return [weekdayOf(day), loc - day * 1440, off];
};

# Published hours, minutes of the local day [open, close), Sunday first; nil = closed all day.
# Federal holidays are not in the published data, so they are not modelled.
var TOWERS = {
    KEZM: { icao: "KEZM", tower: "Heart of Georgia Tower", traffic: "Heart of Georgia", ctaf: 124.55,
            freqs: [124.55, 121.175], std: -5, dst: 1,
            hours: [nil, [420, 1080], [420, 1080], [420, 1080], [420, 1080], [480, 720], nil],
            hours_text: "Mon-Thu 0700-1800, Fri 0800-1200 local",
            source: "AirNav, FAA data effective 24 Dec 2026" },
};
var isOpen = func(t, wday, minute) {
    var span = t.hours[wday];
    return span != nil and minute >= span[0] and minute < span[1];
};
var DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
var closedText = func(t) sprintf("%s is closed (open %s). %.2f is the CTAF: no clearances. "
    ~ "Self-announce: \"%s traffic, <call sign>, <position and intentions>, %s.\"",
    t.tower, t.hours_text, t.ctaf, t.traffic, t.traffic);

# ---------------------------------------------------------------- in the sim
var simLocal = func(t) localTime(getprop("/sim/time/utc/year"), getprop("/sim/time/utc/month"),
    getprop("/sim/time/utc/day"), getprop("/sim/time/utc/hour"), getprop("/sim/time/utc/minute"),
    t.std, t.dst);
var openNow = func(t) { var l = simLocal(t); return isOpen(t, l[0], l[1]); };
var stamp = func(t) { var l = simLocal(t);
    sprintf("%s %02d:%02d UTC%+d", DAYS[l[0]], math.floor(l[1] / 60), imod(l[1], 60), l[2]); };

var main = func(addon) {
    var N = props.globals.getNode("/sim/mga-tower-hours", 1);
    if (getprop("/sim/mga-tower-hours/enabled") == nil) setprop("/sim/mga-tower-hours/enabled", 1);
    var on = func { return getprop("/sim/mga-tower-hours/enabled") ? 1 : 0; };
    var later = func(sec, fn) { var tm = maketimer(sec, fn); tm.singleShot = 1; tm.start(); return tm; };
    var near = func(icao, nm) {
        var apt = airportinfo(icao);
        if (apt == nil) return 0;
        var here = geo.aircraft_position();
        return here.distance_to(geo.Coord.new().set_latlon(apt.lat, apt.lon)) < nm * 1852;
    };
    var tell = func(text) {
        print("mga-tower-hours: ", text);
        if (contains(globals, "RgATC") and contains(RgATC, "showPopup")) RgATC.showPopup(text);
        else screen.log.write(text);
    };
    # the tower whose frequency a Red Griffin call goes out on, if it is closed now
    # the tower in TOWERS whose frequency a Red Griffin call goes out on, open or closed
    var towerFor = func {
        var pairs = [];
        if (contains(RgATC, "selectedComAirportId") and RgATC.selectedComAirportId != "")
            append(pairs, [RgATC.selectedComAirportId, RgATC.selectedComFrequency]);   # Red Griffin's pick
        else
            for (var i = 0; i < 2; i += 1)
                append(pairs, [getprop("/instrumentation/comm[" ~ i ~ "]/airport-id") or "",
                               getprop("/instrumentation/comm[" ~ i ~ "]/frequencies/selected-mhz") or 0]);
        foreach (var p; pairs) {
            if (!contains(TOWERS, p[0])) continue;
            var t = TOWERS[p[0]];
            foreach (var tf; t.freqs)
                if (math.abs(num(p[1]) - tf) < 0.004) return t;
        }
        return nil;
    };
    var closedFor = func { var t = towerFor(); return (t != nil and !openNow(t)) ? t : nil; };
    # Class D: two-way radio contact with the tower is the entry clearance. Red Griffin instead wants a
    # separate "Request CTR" first and otherwise answers "You are not approved in this CTR", so a pilot
    # who calls the open tower for landing is approved into its airspace the way Red Griffin's own
    # Request CTR approval does it (same fields).
    var enterClassD = func(t) {
        if (RgATC.approvedCtr != nil and RgATC.approvedCtr.ident == t.icao) return;
        var c = RgATC.getCtrData(airportinfo(t.icao));
        if (c == nil) return;
        RgATC.currentCtr = c;
        RgATC.approvedCtr = c;
        RgATC.ctr_leaving_warning = 0;
        RgATC.aircraftIsDeparting = 0;
        print("mga-tower-hours: in radio contact with ", t.tower, ": cleared into its Class D airspace");
    };
    var ARRIVAL = ["message_request_approach", "message_request_ils", "message_airfield_in_sight", "message_ils_established"];
    var isArrival = func(m) { foreach (var k; ARRIVAL) if (contains(RgATC, k) and RgATC[k] == m) return 1; return 0; };
    var wrapped = 0;
    var wrap = func {
        if (wrapped or !contains(globals, "RgATC") or !contains(RgATC, "pilotRequest")) return 0;
        var orig = RgATC.pilotRequest;
        RgATC.pilotRequest = func(messageType) {
            if (!on()) return call(orig, [messageType]);
            var t = towerFor();
            if (t == nil) return call(orig, [messageType]);
            if (!openNow(t)) { tell(closedText(t)); return nil; }
            print(sprintf("mga-tower-hours: call %d to %s on %.3f, Red Griffin station '%s', approved airspace %s",
                  messageType, t.tower, num(RgATC.selectedComFrequency) or 0, RgATC.selectedComStationName or "",
                  RgATC.approvedCtr == nil ? "none" : RgATC.approvedCtr.ident));
            if (isArrival(messageType)) {
                enterClassD(t);
                # "airfield in sight" before any arrival call: a real tower takes it as the inbound call
                # and gives the pattern entry, so it goes to Red Griffin as the approach request
                if (messageType == RgATC.message_airfield_in_sight
                    and RgATC.aircraft_status != RgATC.status_requested_approach
                    and RgATC.aircraft_status != RgATC.status_cleared_for_land_approach)
                    messageType = RgATC.message_request_approach;
            }
            return call(orig, [messageType]);
        };
        # Red Griffin's own calls (squawk checks, altitude changes) stop too: nobody is in a closed tower
        if (contains(RgATC, "atcMessage")) {
            var origAtc = RgATC.atcMessage;
            RgATC.atcMessage = func(text, voice) {
                if (on() and closedFor() != nil) {
                    print("mga-tower-hours: tower closed, not said: ", string.replace(text, "\n", " / "));
                    return nil;
                }
                return call(origAtc, [text, voice]);
            };
        }
        wrapped = 1;
        print("mga-tower-hours: Red Griffin ATC follows tower hours");
        return 1;
    };
    var state = {};
    var check = func {
        if (!wrapped) wrap();
        foreach (var icao; keys(TOWERS)) {
            var t = TOWERS[icao];
            var open = openNow(t);
            N.setBoolValue(icao ~ "/open", open);
            if (!contains(state, icao)) {
                # what FlightGear itself loaded for the field (Red Griffin reads the same list)
                var apt = airportinfo(icao);
                var radios = [];
                if (apt != nil) foreach (var c; apt.comms()) append(radios, sprintf("%s %.3f", c.ident, c.frequency));
                print("mga-tower-hours: ", icao, " radios FlightGear loaded: ", size(radios) ? string.join(", ", radios) : "none");
                print(sprintf("mga-tower-hours: %s (%s) %s now (sim %s at the field; %s, %s)", t.tower, icao,
                      open ? "open" : "closed", stamp(t), t.hours_text, t.source));
            } elsif (state[icao] != open and on() and near(icao, 30)) {
                tell(open ? sprintf("%s is open now (%s). Call the tower on %.2f.", t.tower, t.hours_text, t.ctaf)
                          : sprintf("%s has closed for the day (%s). %.2f is now the CTAF: self-announce, no clearances.",
                                    t.tower, t.hours_text, t.ctaf));
            }
            state[icao] = open;
        }
    };
    var timer = maketimer(20, check);
    setlistener("/sim/signals/fdm-initialized", func(v) {
        if (!v.getBoolValue()) return;
        later(2, check);
        if (!timer.isRunning) timer.start();
    }, 1, 0);
}
