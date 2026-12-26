# mga-career: the career ledger. Pays for graded lessons (mga-lessons), bills rental by the Hobbs
# meter, keeps your savings and buys the hangar and the house, which then stand at your home field.
# GPL-2.0-or-later.
#
# Files, in $FG_HOME/Export/mga-career/:
#   career.xml       your career (balance, Hobbs, what you own and where), read at start, saved on change
#   ledger.jsonl     one line per transaction (schema mga-career-ledger/1); tools/career_report.py reads it
#   missions.jsonl   one line per finished mission (Bigfoot photo hunt), with every photo's grade
#   career-rates.xml optional: your own copy of data/career-rates.xml

var SCHEMA = "mga-career-ledger/1";
var careerN = props.globals.getNode("/sim/mga-career", 1);
var stateN = careerN.getNode("state", 1);
var rates = nil;          # hash, from career-rates.xml
var basePath = "";
var models = {};          # goal id -> model node
var hobbsAtStart = nil;   # meter reading when the engine started this flight
var lastT = nil;
var recent = [];          # last few ledger lines, newest first, for the window

# profile: "" is your career; any other name keeps a separate career (its own balance, ledger,
# photos and buildings) in Export/mga-career-NAME, so board checks and tests never touch yours
var profileName = func {
    var p = getprop("/sim/mga-career/profile") or "";
    var out = "";
    for (var i = 0; i < size(p); i += 1) {      # letters, digits, - and _ only
        var c = p[i];
        if ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 45 or c == 95)
            out ~= chr(c);
    }
    return out;
};
var exportDir = func {
    var p = profileName();
    return getprop("/sim/fg-home") ~ "/Export/mga-career" ~ (p == "" ? "" : "-" ~ p);
};
# real (computer) local time, as FlightGear's /sim/time/real/* and the Logbook keep it
var realLocalStamp = func {
    var r = [getprop("/sim/time/real/year"), getprop("/sim/time/real/month"), getprop("/sim/time/real/day"),
             getprop("/sim/time/real/hour"), getprop("/sim/time/real/minute"), getprop("/sim/time/real/second")];
    return sprintf("%04d-%02d-%02d %02d:%02d:%02d", r[0] or 0, r[1] or 0, r[2] or 0, r[3] or 0, r[4] or 0, r[5] or 0);
};
var setting = func(name, dflt) { var v = careerN.getValue(name); return v == nil ? dflt : v; };
var num = func(n, name, dflt) { var v = n == nil ? nil : n.getValue(name); return v == nil ? dflt : v; };
var utcStamp = func {
    var r = [getprop("/sim/time/real/year"), getprop("/sim/time/real/month"), getprop("/sim/time/real/day"),
             getprop("/sim/time/real/hour"), getprop("/sim/time/real/minute"), getprop("/sim/time/real/second")];
    return sprintf("%04d-%02d-%02dT%02d:%02d:%02dZ", r[0] or 0, r[1] or 0, r[2] or 0, r[3] or 0, r[4] or 0, r[5] or 0);
};
# one-shot timer (maketimer rather than settimer, which FlightGear's add-on loader discourages)
var later = func(secs, f) { var t = maketimer(secs, f); t.singleShot = 1; t.start(); return t; };

var tell = func(msg, secs = 6) {
    logprint(LOG_ALERT, "mga-career: ", msg);
    careerN.setValue("last-tip", msg);
    if (setting("popups", 1)) gui.popupTip(msg, secs);
};

# --------------------------------------------------------------- rates

# for a rates file copied before these settings existed
var BIGFOOT_DEFAULTS = {"spotter-nm": 1.5, "spotter-agl-ft": 2000, "spotter-interval-s": 30};

var loadRates = func {
    # loadxml needs a node in the global tree (a detached node's path is "", the root)
    careerN.removeChild("rates");
    var n = careerN.getNode("rates", 1);
    var own = exportDir() ~ "/career-rates.xml";
    var src = own;
    var err = [];
    var ok = call(func { return io.read_properties(own, n, 1); }, [], nil, nil, err);
    if (size(err) or ok == nil) {
        careerN.removeChild("rates");
        n = careerN.getNode("rates", 1);
        src = basePath ~ "/data/career-rates.xml";
        io.read_properties(src, n);
    }
    var r = {source: src, startBalance: num(n, "start-balance", 0), homeField: num(n, "home-field", "KEZM"),
             lessons: {}, lessonRule: nil, rental: [], rentalDefault: nil, goals: [], bigfoot: {}};
    var l = n.getNode("lessons", 1);
    r.lessonRule = {meets_bonus: num(l, "meets-bonus", 0.25), not_yet_share: num(l, "not-yet-share", 0.5),
                    base: num(l, "default-base", 150)};
    foreach (var c; l.getChildren("lesson")) r.lessons[c.getValue("id") or ""] = num(c, "base", r.lessonRule.base);
    var rn = n.getNode("rental", 1);
    r.rentalDefault = {name: "this aircraft", rate: num(rn, "default-rate", 200), match: []};
    foreach (var c; rn.getChildren("aircraft")) {
        var m = [];
        foreach (var w; c.getChildren("match")) append(m, w.getValue() or "");
        append(r.rental, {name: c.getValue("name") or "", rate: num(c, "rate", r.rentalDefault.rate), match: m});
    }
    foreach (var c; n.getNode("goals", 1).getChildren("goal"))
        append(r.goals, {id: c.getValue("id"), name: c.getValue("name") or c.getValue("id"),
                         price: num(c, "price", 0), model: c.getValue("model"), side: num(c, "side-m", 150)});
    var b = n.getNode("bigfoot", 1);
    foreach (var k; ["height-m", "spawn-min-nm", "spawn-max-nm", "hint-radius-nm", "walk-mps", "run-mps",
                     "spook-m", "spook-agl-ft", "clear-fraction", "blurry-fraction", "clear-pay",
                     "blurry-pay", "centre-bonus", "time-limit-min", "spotter-nm", "spotter-agl-ft",
                     "spotter-interval-s"])
        r.bigfoot[k] = num(b, k, contains(BIGFOOT_DEFAULTS, k) ? BIGFOOT_DEFAULTS[k] : nil);
    rates = r;
};

var lessonRule = func(id) {
    var r = rates.lessonRule;
    return {base: contains(rates.lessons, id) ? rates.lessons[id] : r.base,
            meets_bonus: r.meets_bonus, not_yet_share: r.not_yet_share};
};
var rentalRate = func { return rateFor(getprop("/sim/aircraft") or "", rates.rental, rates.rentalDefault); };

# --------------------------------------------------------------- state

var balance = func { return stateN.getValue("balance-cents") or 0; };
var enabled = func { return stateN.getValue("enabled") ? 1 : 0; };

var saveState = func {
    var err = [];
    call(func {
        os.path.new(exportDir() ~ "/x").create_dir();
        io.write_properties(exportDir() ~ "/career.xml", stateN);
    }, [], nil, nil, err);
    if (size(err)) logprint(LOG_ALERT, "mga-career: could not save career.xml: ", err[0]);
};

var loadState = func {
    var err = [];
    call(func { io.read_properties(exportDir() ~ "/career.xml", stateN, 1); }, [], nil, nil, err);
    if (stateN.getValue("balance-cents") == nil) {
        stateN.setBoolValue("enabled", 0);
        stateN.setValue("balance-cents", 0);
        stateN.setValue("hobbs-hours", 0);
    }
    if (stateN.getValue("home-field") == nil) stateN.setValue("home-field", rates.homeField);
};

# Append one transaction to the ledger and move the balance. Returns the line.
var post = func(kind, c, memo, extra = nil) {
    var bal = balance() + c;
    stateN.setValue("balance-cents", bal);
    var line = {schema: SCHEMA, utc: utcStamp(), kind: kind, amount_cents: c, balance_cents: bal, memo: memo,
                pilot: getprop("/sim/multiplay/callsign") or "", aircraft: getprop("/sim/aircraft") or ""};
    if (extra != nil) foreach (var k; keys(extra)) line[k] = extra[k];
    var err = [];
    call(func {
        os.path.new(exportDir() ~ "/x").create_dir();
        var fh = io.open(exportDir() ~ "/ledger.jsonl", "a");
        io.write(fh, json(line) ~ "\n");
        io.close(fh);
    }, [], nil, nil, err);
    if (size(err)) logprint(LOG_ALERT, "mga-career: could not write the ledger: ", err[0]);
    var e2 = [];
    call(func record(kind, c, extra), [], nil, nil, e2);       # the In-game Revenue Service's books (irs.nas)
    if (size(e2)) logprint(LOG_ALERT, "mga-career: tax books: ", e2[0]);
    saveState();
    recent = [line] ~ (size(recent) > 7 ? subvec(recent, 0, 7) : recent);
    careerN.setValue("last/kind", kind);
    careerN.setValue("last/amount-cents", c);
    careerN.setValue("last/memo", memo);
    careerN.setValue("last/serial", (careerN.getValue("last/serial") or 0) + 1);
    return line;
};

# a tip a little after the career starts or resumes (rarely, the creepy-Bigfoot patch note)
var tipTimer = nil;
var irsTimer = nil;      # held here so the timer is not collected before it fires
var startTipLater = func {
    var ti = careerN.getValue("tip-r");      # tests set it to pick the tip
    tipTimer = later(9, func tell(startTip(ti != nil ? ti : rand()), 7));
    irsTimer = later(20, func { var e = []; call(remind, [], nil, nil, e); if (size(e)) logprint(LOG_ALERT, "mga-career: tax reminder: ", e[0]); });
};

var startCareer = func {
    if (enabled()) { tell("Your career is already running: " ~ money(balance())); startTipLater(); return; }
    stateN.setBoolValue("enabled", 1);
    if (stateN.getValue("started-utc") == nil) {
        stateN.setValue("started-utc", utcStamp());
        post("start", cents(rates.startBalance), "Career started: savings you bring with you");
    } else saveState();
    hobbsAtStart = engineRunning() ? (stateN.getValue("hobbs-hours") or 0) : nil;
    tell(sprintf("Career on. Balance %s. Lessons pay, rental is billed by the Hobbs.", money(balance())), 8);
    startTipLater();
};

var pauseCareer = func {
    if (!enabled()) return;
    billFlight("career paused");
    stateN.setBoolValue("enabled", 0);
    saveState();
    tell("Career paused: no pay and no rental until you turn it back on.");
};

# --------------------------------------------------------------- Hobbs and rental

var engineRunning = func { return getprop("/engines/engine[0]/running") ? 1 : 0; };

var billFlight = func(why) {
    if (hobbsAtStart == nil) return;
    var now = stateN.getValue("hobbs-hours") or 0;
    var r = rentalRate();
    var b = rentalBill(hobbsAtStart, now, r.rate);
    hobbsAtStart = nil;
    if (b.tenths > 0) {
        post("rental", -b.cents, sprintf("%s, %.1f Hobbs at %s/hr", r.name == "this aircraft" ? (getprop("/sim/description") or "aircraft") : r.name,
                                          b.tenths / 10, money(cents(r.rate))),
             {hobbs_tenths: b.tenths, rate_per_hour: r.rate, why: why});
        tell(sprintf("Rental %s (%.1f Hobbs). Balance %s", money(b.cents), b.tenths / 10, money(balance())));
    } else saveState();
};

var hobbsTick = func {
    var t = getprop("/sim/time/elapsed-sec") or 0;
    var dt = lastT == nil ? 0 : t - lastT;
    lastT = t;
    if (!enabled()) return;
    var run = engineRunning();
    if (run and dt > 0 and dt < 5) stateN.setValue("hobbs-hours", (stateN.getValue("hobbs-hours") or 0) + dt / 3600);
    if (run and hobbsAtStart == nil) hobbsAtStart = stateN.getValue("hobbs-hours") or 0;
    if (!run and hobbsAtStart != nil) billFlight("engine stopped");
    if (hobbsAtStart != nil) {
        var r = rentalRate();
        careerN.setValue("flight/hobbs", (stateN.getValue("hobbs-hours") or 0) - hobbsAtStart);
        careerN.setValue("flight/rate", r.rate);
        careerN.setValue("flight/aircraft", r.name);
    }
};

# --------------------------------------------------------------- lesson pay

var onLesson = func {
    if (!enabled()) return;
    var n = props.globals.getNode("/sim/mga-lessons/last-result", 1);
    var id = n.getValue("lesson") or "";
    var grade = n.getValue("grade") or "";
    var score = n.getValue("score");
    var rule = lessonRule(id);
    var c = lessonPay(rule, score, grade);
    var gtxt = grade == "meets-standard" ? "meets the standard" : (grade == "not-yet" ? "not yet" : grade);
    if (c > 0) {
        post("lesson", c, sprintf("%s: %s, score %.0f", id, gtxt, score),
             {lesson: id, grade: grade, score: score, base: rule.base, result_file: n.getValue("file") or ""});
        tell(sprintf("Lesson pay %s (%s, score %.0f). Balance %s", money(c), gtxt, score, money(balance())), 8);
    } else {
        tell(sprintf("No pay for %s (%s).", id, gtxt));
    }
};

# --------------------------------------------------------------- goals: the hangar and the house

var goal = func(id) { foreach (var g; rates.goals) if (g.id == id) return g; return nil; };
var owned = func(id) { return stateN.getValue("owned/" ~ id ~ "/bought") ? 1 : 0; };

var defaultSpot = func(g) {
    var apt = airportinfo(stateN.getValue("home-field") or rates.homeField);
    if (apt == nil) return nil;
    var best = nil;
    foreach (var rid; keys(apt.runways)) {
        var r = apt.runways[rid];
        if (best == nil or r.length > best.length) best = r;
    }
    if (best == nil) return {lat: apt.lat, lon: apt.lon, hdg: 0};
    var mid = moveLatLon(best.lat, best.lon, best.heading, best.length / 2);
    var p = moveLatLon(mid[0], mid[1], best.heading + 90, best.width / 2 + g.side);
    # face the runway (-X is the model's front)
    return {lat: p[0], lon: p[1], hdg: math.fmod(best.heading + 270, 360)};
};

var place = func(id, tries = 0) {
    var g = goal(id);
    if (g == nil or g.model == nil) return;
    var o = stateN.getNode("owned/" ~ id, 1);
    if (o.getValue("lat") == nil) {
        var s = defaultSpot(g);
        if (s == nil) return;
        o.setValue("lat", s.lat); o.setValue("lon", s.lon); o.setValue("hdg", s.hdg);
        saveState();
    }
    var lat = o.getValue("lat"); var lon = o.getValue("lon");
    var elev = geo.elevation(lat, lon);
    if (elev == nil) {   # scenery not loaded there yet
        if (tries < 60) later(5, func place(id, tries + 1));
        return;
    }
    if (contains(models, id) and models[id] != nil) models[id].remove();
    models[id] = geo.put_model(basePath ~ "/" ~ g.model, lat, lon, elev, o.getValue("hdg") or 0);
    if (id == "house") placeGallery();
};

# ------------------------------------------------------------ your photos on the house's wall
# The newest photos with a picture (up to GALLERY_MAX) hang framed inside the house on the back
# wall, facing the door. The gallery is its own model, written next to the pictures (photos/
# gallery-N.ac, a new name each time so FlightGear doesn't reuse an old one), and placed with the
# house. House model: back wall's inner face at x = 8.8 m, room 0.2..8.8 by -5.8..5.8 m (Y up).
var GALLERY_MAX = 6;

var rememberPhoto = func(file, grade, subject, when) {
    var n = stateN.getNode("photos", 1);
    var kids = n.getChildren("photo");
    var p = n.getChild("photo", size(kids), 1);
    p.setValue("file", file); p.setValue("grade", grade); p.setValue("subject", subject); p.setValue("when", when);
    var all = n.getChildren("photo");          # keep the newest 24
    if (size(all) > 24) {
        var keep = [];
        foreach (var c; subvec(all, size(all) - 24)) append(keep, c.getValues());
        n.removeChildren("photo");
        forindex (var i; keep) n.getChild("photo", i, 1).setValues(keep[i]);
    }
    saveState();
    if (owned("house")) placeGallery();
};

var galleryAc = func(files) {
    var out = ["AC3Db",
               'MATERIAL "frame" rgb 0.25 0.17 0.10  amb 0.25 0.17 0.10  emis 0 0 0  spec 0.1 0.1 0.1  shi 16  trans 0',
               'MATERIAL "photo" rgb 1 1 1  amb 1 1 1  emis 0.15 0.15 0.15  spec 0 0 0  shi 0  trans 0',
               "OBJECT world", "kids " ~ (2 * size(files))];
    var n = size(files);
    var quad = func(name, mat, tex, x, y0, y1, z0, z1) {
        # faces -X (toward the door): counter-clockwise seen from there, +Z to the right
        append(out, "OBJECT poly", 'name "' ~ name ~ '"');
        if (tex != nil) append(out, 'texture "' ~ tex ~ '"');
        append(out, "numvert 4",
               sprintf("%.3f %.3f %.3f", x, y0, z0), sprintf("%.3f %.3f %.3f", x, y0, z1),
               sprintf("%.3f %.3f %.3f", x, y1, z1), sprintf("%.3f %.3f %.3f", x, y1, z0),
               "numsurf 1", "SURF 0x10", "mat " ~ mat, "refs 4",
               "0 0 0", "1 1 0", "2 1 1", "3 0 1", "kids 0");
    };
    forindex (var i; files) {
        var zc = (i - (n - 1) / 2) * 1.75;
        quad("frame-" ~ i, 0, nil, 8.79, 1.235, 2.085, zc - 0.71, zc + 0.71);
        quad("photo-" ~ i, 1, files[i], 8.78, 1.285, 2.015, zc - 0.65, zc + 0.65);
    }
    return join("\n", out) ~ "\n";
};

var writeGallery = func {
    var files = [];
    var kids = stateN.getNode("photos", 1).getChildren("photo");
    for (var i = size(kids) - 1; i >= 0 and size(files) < GALLERY_MAX; i -= 1) {
        var f = kids[i].getValue("file") or "";
        if (f == "" or substr(f, 0, 7) != "photos/") continue;
        var name = substr(f, 7);
        if (io.stat(exportDir() ~ "/photos/" ~ name) == nil) continue;
        append(files, name);
    }
    if (!size(files)) return nil;
    var path = exportDir() ~ "/photos/gallery-" ~ size(kids) ~ ".ac";
    var err = [];
    call(func {
        var fh = io.open(path, "w");
        io.write(fh, galleryAc(files));
        io.close(fh);
    }, [], nil, nil, err);
    if (size(err)) { logprint(LOG_ALERT, "mga-career: could not write the gallery: ", err[0]); return nil; }
    return path;
};

var placeGallery = func {
    if (contains(models, "gallery") and models["gallery"] != nil) { models["gallery"].remove(); models["gallery"] = nil; }
    var o = stateN.getNode("owned/house", 1);
    if (!owned("house") or o.getValue("lat") == nil) return;
    var path = writeGallery();
    if (path == nil) return;
    var elev = geo.elevation(o.getValue("lat"), o.getValue("lon"));
    if (elev == nil) return;
    models["gallery"] = geo.put_model(path, o.getValue("lat"), o.getValue("lon"), elev, o.getValue("hdg") or 0);
    logprint(LOG_INFO, "mga-career: photos on the house wall: ", path);
};

var buy = func(id) {
    var g = goal(id);
    if (g == nil) return;
    if (!enabled()) { tell("Start your career first (Career menu)."); return; }
    if (owned(id)) { tell("You already own the " ~ g.name ~ "."); return; }
    var p = cents(g.price);
    if (balance() < p) {
        tell(sprintf("The %s costs %s; you have %s (%s to go).", g.name, money(p), money(balance()), money(p - balance())), 8);
        return;
    }
    post("purchase", -p, "Bought: " ~ g.name, {goal: id});
    stateN.setBoolValue("owned/" ~ id ~ "/bought", 1);
    stateN.setValue("owned/" ~ id ~ "/bought-utc", utcStamp());
    saveState();
    place(id);
    tell(sprintf("You own the %s. It's at %s. Balance %s", g.name, stateN.getValue("home-field"), money(balance())), 10);
};

# Put a building you own 30 m in front of where the aircraft is parked, facing it.
var moveHere = func(id) {
    var g = goal(id);
    if (g == nil or !owned(id)) { tell("You don't own that yet."); return; }
    var hdg = getprop("/orientation/heading-deg") or 0;
    var p = moveLatLon(getprop("/position/latitude-deg"), getprop("/position/longitude-deg"), hdg, 30 + (id == "house" ? 10 : 6));
    var o = stateN.getNode("owned/" ~ id, 1);
    o.setValue("lat", p[0]); o.setValue("lon", p[1]); o.setValue("hdg", math.fmod(hdg + 180, 360));
    saveState();
    place(id);
    tell("Moved the " ~ g.name ~ " in front of you.");
};

var placeOwned = func { foreach (var g; rates.goals) if (owned(g.id)) place(g.id); };

var setHome = func {
    var apt = airportinfo();
    if (apt == nil) return;
    stateN.setValue("home-field", apt.id);
    foreach (var g; rates.goals) {
        var o = stateN.getNode("owned/" ~ g.id, 1);
        o.removeChild("lat"); o.removeChild("lon"); o.removeChild("hdg");
    }
    saveState();
    placeOwned();
    tell("Home field is now " ~ apt.id ~ " (" ~ apt.name ~ ").");
};

# --------------------------------------------------------------- start-up

var timer = maketimer(1, func {
    var err = [];
    call(hobbsTick, [], nil, nil, err);
    if (size(err)) logprint(LOG_ALERT, "mga-career: ", err[0], " at ", err[1] or "?", ":", err[2] or "?");
});

var init = func(path) {
    basePath = path;
    loadRates();
    loadState();
    if (getprop("/sim/mga-career/autostart")) startCareer();
    timer.start();
    var ae = [];
    call(agInit, [], nil, nil, ae);       # ag jobs (ag.nas): rules, crop prices
    if (size(ae)) logprint(LOG_ALERT, "mga-career: ag jobs: ", ae[0]);
    var fe = [];
    call(fwInit, [], nil, nil, fe);       # fish passage survey (fishway.nas)
    if (size(fe)) logprint(LOG_ALERT, "mga-career: fish passage survey: ", fe[0]);
    var pe = [];
    call(progressInit, [], nil, nil, pe);  # missions in order (progress.nas)
    if (size(pe)) logprint(LOG_ALERT, "mga-career: mission order: ", pe[0]);
    setlistener("/sim/mga-lessons/last-result/file", func {
        var err = [];
        call(onLesson, [], nil, nil, err);
        if (size(err)) logprint(LOG_ALERT, "mga-career: lesson pay: ", err[0]);
    }, 0, 1);
    setlistener("/sim/signals/exit", func { billFlight("simulator closed"); saveState(); }, 0, 0);
    var once = func placeOwned();
    if (getprop("/sim/signals/fdm-initialized")) later(3, once);
    else {
        var l = setlistener("/sim/signals/fdm-initialized", func(n) {
            if (n.getBoolValue()) { removelistener(l); later(3, once); }
        }, 0, 0);
    }
    logprint(LOG_INFO, "mga-career: ", enabled() ? "career on, balance " ~ money(balance()) : "career off (Career menu to start)",
             "; rates from ", rates.source);
};
