# mga-career mission: the Bigfoot photo hunt. He's been seen causing a ruckus somewhere near you;
# find him from the air and get a clear photo from the cockpit. GPL-2.0-or-later.
#
# He stands 2.7 m (about 9 ft) tall, so from 1,000 ft he's a speck: fly low and slow, and zoom the
# view (x / X) like a camera's zoom. A photo counts only from the cockpit view. A high-wing, slow
# twin like the Skymaster is the best camera ship. Fly him over too low and close and he runs.

var bfN = careerN.getNode("bigfoot", 1);
var hunt = nil;   # the mission in progress

var RUCKUS = [
    "knocked over a farmer's round bales and rolled one into the road",
    "spooked a herd of cattle through two fences",
    "tipped over a deer stand and walked off with the cooler",
    "rattled the grain bins at a farm all night",
    "left footprints 20 inches long across a peanut field",
    "chased a pack of coyotes out of the pines",
];
var DIRS = ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"];
var dirWord = func(brg) { return DIRS[int(math.fmod(brg + 22.5, 360) / 45)]; };

var B = func(k) { return rates.bigfoot[k]; };
var NM = 1852;

var groundAt = func(lat, lon) {
    var g = geodinfo(lat, lon);
    if (g == nil) return nil;
    var solid = g[1] == nil ? 1 : (contains(g[1], "solid") ? g[1].solid : 1);
    var names = (g[1] != nil and contains(g[1], "names") and g[1].names != nil) ? g[1].names : [];
    var paved = 0;
    var grass = 0;
    foreach (var nm; names) {
        if (pavedName(nm)) paved = 1;
        if (find("grass", lc(nm)) >= 0) grass = 1;
    }
    return {elev: g[0], solid: solid, paved: paved, grass: grass, name: size(names) ? names[0] : ""};
};

# The board check's spot: off the pavement, in front of the nose and inside the normal view. Tries
# close-m first, then a little farther, and swings right from close-deg until the ground isn't a
# runway, taxiway or apron.
# The runway you're on and lined up with (nearest airport), with your offset from its centerline.
var runwayUnder = func(lat, lon, hdg) {
    var apt = airportinfo();
    if (apt == nil) return nil;
    foreach (var rid; keys(apt.runways)) {
        var r = apt.runways[rid];
        var dh = math.fmod(hdg - r.heading + 540, 360) - 180;
        if (absv(dh) > 30) continue;
        var v = nedOffset(r.lat, r.lon, 0, lat, lon, 0);
        var c = math.cos(r.heading * D2R); var sn = math.sin(r.heading * D2R);
        var along = v[0] * c + v[1] * sn;
        var cross = -v[0] * sn + v[1] * c;
        if (absv(cross) <= r.width / 2 + 5 and along > -60 and along < r.length + 60)
            return {id: rid, icao: apt.id, heading: r.heading, width: r.width, cross: cross};
    }
    return nil;
};

var closeSpot = func(lat0, lon0, hdg0) {
    var rw = runwayUnder(lat0, lon0, hdg0);
    if (rw != nil) {
        # 5 m (16 ft) past the left edge, about 16 deg left of the nose: in the grass beside the
        # runway, in the clear part of the windshield. On the right side the Warrior's windshield
        # post and compass cover roughly 8 to 15 deg (seen on the bench); the left post is at 19 deg.
        var deg = bfN.getValue("close-side-deg") or 16;
        var b = besideRunway(-rw.cross, rw.width, 5, deg, bfN.getValue("close-m") or 45);
        var p = moveLatLon(lat0, lon0, rw.heading, b[0]);
        p = moveLatLon(p[0], p[1], rw.heading - 90, b[1]);
        var g = groundAt(p[0], p[1]);
        var d = distM(lat0, lon0, p[0], p[1]);
        return {p: p, d: d, a: math.fmod(bearingDeg(lat0, lon0, p[0], p[1]) - hdg0 + 540, 360) - 180,
                grass: g != nil ? g.grass : 0, name: (g != nil ? g.name : "?") ~ " beside " ~ rw.icao ~ " " ~ rw.id};
    }
    var cm = bfN.getValue("close-m") or 45;
    var cd = bfN.getValue("close-deg");
    if (cd == nil) cd = 8;
    foreach (var d; [cm, cm * 1.4, cm * 2]) {
        for (var a = cd; a <= 24; a += 2) {
            var p = moveLatLon(lat0, lon0, hdg0 + a, d);
            var g = groundAt(p[0], p[1]);
            if (g != nil and g.solid and !g.paved) return {p: p, d: d, a: a, grass: g.grass, name: g.name};
        }
    }
    return {p: moveLatLon(lat0, lon0, hdg0 + cd, cm), d: cm, a: cd, grass: 0, name: "?"};
};

var status = func(s) { bfN.setValue("status", s); };

var start = func {
    if (hunt != nil) { tell("The Bigfoot hunt is already on. " ~ hint()); return; }
    var lat0 = getprop("/position/latitude-deg");
    var lon0 = getprop("/position/longitude-deg");
    var spot = nil;
    var tl = bfN.getValue("test-lat");
    var close = bfN.getValue("close") ? 1 : 0;
    var hdg0 = getprop("/orientation/heading-deg") or 0;
    if (tl != nil) spot = [tl, bfN.getValue("test-lon")];
    elsif (close) {
        # the 2-minute board check: standing on the ground beside the pavement, about 45 m out and a
        # little right of the nose, in sight through the windshield (at 20 deg the Warrior's compass
        # hid him) and close enough for a clear photo without zooming. close-m and close-deg change it.
        var cs = closeSpot(lat0, lon0, hdg0);
        spot = cs.p;
        bfN.setValue("test-stand", 1);
        bfN.setValue("test-hdg", math.fmod(hdg0 + cs.a + 540, 360));
        bfN.setValue("close-ground", cs.name);
        logprint(LOG_INFO, sprintf("mga-career: close sighting %d m out, %d deg %s, on %s", cs.d, absv(cs.a), cs.a < 0 ? "left" : "right", cs.name));
    }
    else {
        for (var i = 0; i < 40 and spot == nil; i += 1) {
            var d = (B("spawn-min-nm") + rand() * (B("spawn-max-nm") - B("spawn-min-nm"))) * NM;
            var p = moveLatLon(lat0, lon0, rand() * 360, d);
            var g = groundAt(p[0], p[1]);
            if (g != nil and g.solid) spot = p;
        }
        if (spot == nil) {   # scenery not loaded that far yet: take the first spot and check again later
            spot = moveLatLon(lat0, lon0, rand() * 360, B("spawn-min-nm") * NM);
        }
    }
    var off = (bfN.getValue("test-lat") != nil or close) ? [spot[0], spot[1]] :
              moveLatLon(spot[0], spot[1], rand() * 360, rand() * 0.75 * B("hint-radius-nm") * NM);
    hunt = {lat: spot[0], lon: spot[1], hdg: bfN.getValue("test-hdg") or rand() * 360, elev: nil,
            hintLat: off[0], hintLon: off[1], model: nil, t0: getprop("/sim/time/elapsed-sec") or 0,
            nextTurn: 0, running: 0, photos: [], best: nil, ruckus: RUCKUS[int(rand() * size(RUCKUS))],
            moved: 0, stand: bfN.getValue("test-stand") ? 1 : 0, startedUtc: utcStamp(), nextCall: 0, close: close,
            creepy: 0};
    # every so often the old creepy Bigfoot comes back (Halloween night: 3 AM, or a rare night);
    # the night chance is rolled once per hunt, and the clock is looked at again as he's watched
    var tr = bfN.getValue("test-creepy-r");
    hunt.creepyR = tr != nil ? tr : rand();
    hunt.creepy = creepyNow(hunt.creepyR);
    hunt.creepyCheck = hunt.t0;
    bfN.setValue("active", 1);
    status("searching");
    updateModel();
    if (close) {
        var cs = {d: 0, grass: 0};
        cs.d = distM(lat0, lon0, spot[0], spot[1]);
        cs.grass = find("rass", bfN.getValue("close-ground") or "") >= 0;
        cs.rwy = find(" beside ", bfN.getValue("close-ground") or "") >= 0;
        tell(sprintf("Bigfoot sighting! He %s, and now he's standing %s about %d ft away, at your %d o'clock. Ctrl-O takes his photo from the cockpit.",
                     hunt.ruckus, cs.rwy ? (cs.grass ? "in the grass off the left side of the runway" : "just off the left side of the runway") : (cs.grass ? "in the grass" : "on open ground"),
                     math.round(cs.d * M2FT / 10) * 10, clockOf(bearingDeg(lat0, lon0, hunt.lat, hunt.lon), hdg0)), 14);
        bfTimer.start();
        return;
    }
    var msg = sprintf("Bigfoot sighting! He %s. Reported within %.0f nm of a spot %.0f nm %s of you. Get a clear photo from the cockpit.",
                      hunt.ruckus, B("hint-radius-nm"), distM(lat0, lon0, hunt.hintLat, hunt.hintLon) / NM,
                      dirWord(bearingDeg(lat0, lon0, hunt.hintLat, hunt.hintLon)));
    tell(msg, 14);
    var ac = lc(getprop("/sim/aircraft") or "");
    if (find("337", ac) < 0 and find("skymaster", ac) < 0)
        logprint(LOG_INFO, "mga-career: tip: the Skymaster makes the best camera ship for this");
    bfTimer.start();
};

var hint = func {
    if (hunt == nil) return "No hunt on. Career > Bigfoot photo hunt starts one.";
    var lat = getprop("/position/latitude-deg"); var lon = getprop("/position/longitude-deg");
    var d = distM(lat, lon, hunt.hintLat, hunt.hintLon) / NM;
    var b = bearingDeg(lat, lon, hunt.hintLat, hunt.hintLon);
    var left = B("time-limit-min") - ((getprop("/sim/time/elapsed-sec") or 0) - hunt.t0) / 60;
    if (d <= B("hint-radius-nm"))
        return sprintf("You're in the sighting area (%.0f nm across). Search low and slow. %d min left.", 2 * B("hint-radius-nm"), left);
    return sprintf("Sighting area: %.1f nm away, bearing %03d (%s). %d min left.", d, b, dirWord(b), left);
};
var showHint = func tell(hint(), 8);

# Whether the creepy model should stand there now, from the sim clock and this hunt's roll r.
var creepyNow = func(r) {
    var mk0 = bfN.getValue("model") or "";
    if (mk0 != "" and mk0 != "realistic") return 0;
    var at3 = bfN.getValue("creepy-at-3am"); if (at3 == nil) at3 = 1;
    var ch = bfN.getValue("creepy-night-chance"); if (ch == nil) ch = 0.1;
    var hr = hourOf(getprop("/sim/time/local-time-string"));
    var hwOnly = bfN.getValue("creepy-halloween-only"); if (hwOnly == nil) hwOnly = 1;
    var ld = localDate(getprop("/sim/time/utc/year") or 2000, getprop("/sim/time/utc/month") or 1,
                       getprop("/sim/time/utc/day") or 1, getprop("/sim/time/utc/day-seconds") or 0,
                       getprop("/sim/time/local-offset") or 0);
    var hw = !hwOnly or isHalloween(ld[0], ld[1], hr);
    return creepyTonight(hr, getprop("/sim/time/sun-angle-rad"), r, at3, ch, hw);
};

var updateModel = func {
    var g = groundAt(hunt.lat, hunt.lon);
    if (g == nil) return;   # tile not loaded yet; try next tick
    hunt.elev = g.elev;
    # the model follows these properties (add-model's *-prop), so moving him is setting them
    var posN = bfN.getNode("pos", 1);
    posN.setValue("latitude-deg", hunt.lat);
    posN.setValue("longitude-deg", hunt.lon);
    posN.setValue("elevation-ft", hunt.elev * M2FT);
    posN.setValue("heading-deg", hunt.hdg);
    if (hunt.model == nil) {
        # bigfoot.ac is the realistic model (Blender-made, one texture); model=box takes the old
        # box figure, model=creepy the first Blender pass, kept for a night hunt
        var mk = bfN.getValue("model") or "";
        if (hunt.creepy) mk = "creepy";
        var mf = mk == "box" ? "bigfoot-box.ac" : (mk == "creepy" ? "bigfoot-creepy.ac" : "bigfoot.ac");
        logprint(LOG_INFO, "mga-career: Bigfoot model ", mf);
        var n = props.Node.new({path: basePath ~ "/Models/" ~ mf, name: "mga-career Bigfoot",
                                "latitude-deg": hunt.lat, "longitude-deg": hunt.lon, "elevation-ft": hunt.elev * M2FT,
                                "heading-deg": hunt.hdg, "pitch-deg": 0, "roll-deg": 0,
                                "latitude-deg-prop": posN.getPath() ~ "/latitude-deg",
                                "longitude-deg-prop": posN.getPath() ~ "/longitude-deg",
                                "elevation-ft-prop": posN.getPath() ~ "/elevation-ft",
                                "heading-deg-prop": posN.getPath() ~ "/heading-deg"});
        fgcommand("add-model", n);
        hunt.model = props.globals.getNode(n.getNode("property").getValue());
    }
    bfN.setValue("lat", hunt.lat); bfN.setValue("lon", hunt.lon); bfN.setValue("elev-m", hunt.elev);
};

var tick = func(dt) {
    var t = getprop("/sim/time/elapsed-sec") or 0;
    # the pilot may change the clock (Time Settings): swap the model if the night has changed
    if (t - (hunt.creepyCheck) >= 3) {
        hunt.creepyCheck = t;
        var c = creepyNow(hunt.creepyR);
        if (c != hunt.creepy and hunt.model != nil) {
            hunt.creepy = c;
            hunt.model.remove();
            hunt.model = nil;
            updateModel();
        }
    }
    if ((t - hunt.t0) / 60 > B("time-limit-min")) { finish("time ran out"); return; }
    var lat = getprop("/position/latitude-deg"); var lon = getprop("/position/longitude-deg");
    var away = distM(hunt.lat, hunt.lon, lat, lon);
    var agl = getprop("/position/altitude-agl-ft") or 9999;
    bfN.setValue("distance-m", away);
    var spooked = !hunt.stand and away < B("spook-m") and agl < B("spook-agl-ft");
    if (spooked and !hunt.running) {
        hunt.running = 1;
        status("running");
        logprint(LOG_INFO, "mga-career: Bigfoot spooked at ", int(away), " m");
    }
    if (hunt.running and away > 3 * B("spook-m")) { hunt.running = 0; status("searching"); }
    # A spotter on the ground (the farmer who called it in) talks you onto him once you're close and
    # low enough to see a 9-ft figure: where he is on your clock and how far.
    if (!hunt.close and away < B("spotter-nm") * NM and agl < B("spotter-agl-ft") and t >= hunt.nextCall) {
        hunt.nextCall = t + B("spotter-interval-s");
        var c = clockOf(bearingDeg(lat, lon, hunt.lat, hunt.lon), getprop("/orientation/heading-deg") or 0);
        tell(sprintf("Spotter on the radio: %s at your %d o'clock, about %s.%s",
                     hunt.running ? "he's running" : "he's in the open", c, spokenDist(away),
                     away < 600 ? " Zoom in (x) and take the shot (Ctrl-O)." : ""), 8);
    }
    if (hunt.stand) { updateModel(); return; }
    if (hunt.running) hunt.hdg = bearingDeg(lat, lon, hunt.lat, hunt.lon);   # straight away from you
    elsif (t >= hunt.nextTurn) {
        hunt.hdg = math.fmod(hunt.hdg + (rand() - 0.5) * 120 + 360, 360);
        hunt.nextTurn = t + 20 + rand() * 40;
    }
    var v = hunt.running ? B("run-mps") : B("walk-mps");
    var p = moveLatLon(hunt.lat, hunt.lon, hunt.hdg, v * dt);
    var g = groundAt(p[0], p[1]);
    if (g != nil and g.solid) { hunt.lat = p[0]; hunt.lon = p[1]; hunt.moved += v * dt; }
    else { hunt.hdg = math.fmod(hunt.hdg + 150, 360); }   # water: turn back
    updateModel();
};

var lastTick = nil;
var bfTimer = maketimer(0.5, func {
    if (hunt == nil) { bfTimer.stop(); return; }
    var t = getprop("/sim/time/elapsed-sec") or 0;
    var dt = lastTick == nil ? 0.5 : t - lastTick;
    lastTick = t;
    if (dt <= 0 or dt > 5) return;   # paused, or a jump
    var err = [];
    call(tick, [dt], nil, nil, err);
    if (size(err)) logprint(LOG_ALERT, "mga-career: Bigfoot: ", err[0], " at ", err[1] or "?", ":", err[2] or "?");
});

# Is the ground between the eye and the target? FlightGear's own terrain intersection.
var blockedByGround = func(eye, target) {
    var a = geo.Coord.new().set_latlon(eye[0], eye[1], eye[2]);
    var b = geo.Coord.new().set_latlon(target[0], target[1], target[2]);
    var dir = {x: b.x() - a.x(), y: b.y() - a.y(), z: b.z() - a.z()};
    var hit = get_cart_ground_intersection({x: a.x(), y: a.y(), z: a.z()}, dir);
    if (hit == nil) return 0;
    var h = geo.Coord.new().set_latlon(hit.lat, hit.lon, hit.elevation);
    return a.direct_distance_to(h) < a.direct_distance_to(b) - 3;
};

var photo = func {
    if (hunt == nil) { tell("No hunt on. Career > Bigfoot photo hunt starts one."); return; }
    if (!getprop("/sim/current-view/internal")) { tell("Take the photo from the cockpit view (V to change views)."); return; }
    if (hunt.elev == nil) { tell("Nothing in the picture."); return; }
    var eye = [getprop("/sim/current-view/viewer-lat-deg"), getprop("/sim/current-view/viewer-lon-deg"),
               (getprop("/sim/current-view/viewer-elev-ft") or 0) * FT2M];
    var h = B("height-m");
    var target = [hunt.lat, hunt.lon, hunt.elev + h / 2];
    var att = [getprop("/orientation/heading-deg") or 0, getprop("/orientation/pitch-deg") or 0, getprop("/orientation/roll-deg") or 0];
    var offs = [getprop("/sim/current-view/heading-offset-deg") or 0, getprop("/sim/current-view/pitch-offset-deg") or 0,
                getprop("/sim/current-view/roll-offset-deg") or 0];
    var hfov = getprop("/sim/current-view/field-of-view") or 55;
    var aspect = (getprop("/sim/startup/ysize") or 768) / (getprop("/sim/startup/xsize") or 1024);
    var pic = picture(eye, att, offs, hfov, aspect, target, h);
    # the ground is in the way only when it hides his head, so a hump in a flat field doesn't spoil a
    # shot taken from the ramp
    var blocked = pic.in_frame ? blockedByGround(eye, [hunt.lat, hunt.lon, hunt.elev + 0.9 * h]) : 0;
    var g = gradePhoto(pic, blocked, {clear_fraction: B("clear-fraction"), blurry_fraction: B("blurry-fraction"),
                                     clear_pay: B("clear-pay"), blurry_pay: B("blurry-pay"), centre_bonus: B("centre-bonus")});
    var shot = setting("screenshots", 1);
    var lastShot = getprop("/sim/paths/screenshot-last") or "";
    if (shot) fgcommand("screen-capture");
    var rec = {utc: utcStamp(), grade: g.grade, cents: g.cents, range_m: pic.range_m, frame_fraction: pic.frame_fraction,
               x_deg: pic.x_deg, y_deg: pic.y_deg, fov_deg: hfov, agl_ft: getprop("/position/altitude-agl-ft"),
               ias_kt: getprop("/velocities/airspeed-kt")};
    append(hunt.photos, rec);
    keepPhoto(rec, shot ? lastShot : nil);
    if (hunt.best == nil or g.cents > hunt.best.cents) hunt.best = rec;
    bfN.setValue("photos", size(hunt.photos));
    bfN.setValue("last-grade", g.grade);
    var rng = pic.range_m * M2FT;
    if (g.grade == "clear") {
        tell(sprintf("Got him! Clear photo from %d ft: %s.", rng, g.why), 10);
        finish("clear photo");
    } elsif (g.grade == "blurry") {
        tell(sprintf("Blurry photo from %d ft (%s pay if it's your best): %s.", rng, money(g.cents), g.why), 8);
    } else {
        tell("Photo: " ~ g.why ~ ".", 6);
    }
    return g;
};

# The photo album for the logbook: every photo gets a line in photos.jsonl (when, where, what), and
# its picture is copied into photos/ next to it. `fgfs-mga logbook` lists them by flight. The
# screenshot is written a frame or two after it's asked for, so the copy waits for a new file.
var photoTimers = [];
var fileStamp = func(t) {          # "2026-12-24 09:48:20" -> "2026-12-24_094820"
    var out = "";
    for (var i = 0; i < size(t); i += 1)
        out ~= t[i] == 32 ? "_" : (t[i] == 58 ? "" : chr(t[i]));
    return out;
};
# meta (optional) names another mission's photo: {mission, subject, tag}
var keepPhoto = func(rec, before, meta = nil) {
    var apt = airportinfo();
    var line = {schema: "mga-career-photo/1", real_local: realLocalStamp(), sim_utc: getprop("/sim/time/gmt-string") or "",
                mission: "bigfoot-photo-hunt", subject: (hunt != nil and hunt.creepy) ? "Bigfoot (the creepy one)" : "Bigfoot",
                grade: rec.grade, range_ft: int(rec.range_m * M2FT), agl_ft: int(rec.agl_ft or 0),
                lat: getprop("/position/latitude-deg"), lon: getprop("/position/longitude-deg"),
                airport: apt == nil ? "" : apt.id, aircraft: getprop("/sim/aircraft") or "",
                pilot: getprop("/sim/multiplay/callsign") or "", file: nil};
    if (meta != nil) { line.mission = meta.mission; line.subject = meta.subject; }
    var tag = meta == nil ? "bigfoot" : meta.tag;
    var write = func {
        var err = [];
        call(func {
            os.path.new(exportDir() ~ "/photos/x").create_dir();
            var fh = io.open(exportDir() ~ "/photos.jsonl", "a");
            io.write(fh, json(line) ~ "\n");
            io.close(fh);
        }, [], nil, nil, err);
        if (size(err)) logprint(LOG_ALERT, "mga-career: could not write photos.jsonl: ", err[0]);
        else logprint(LOG_INFO, "mga-career: photo kept for the logbook: ", line.file or "(no picture)");
    };
    if (before == nil) { write(); return; }
    var tries = 0;
    var seen = 0;          # half-seconds since a new screenshot path showed up
    var t = nil;
    t = maketimer(0.5, func {
        tries += 1;
        var now = getprop("/sim/paths/screenshot-last") or "";
        if (now != "" and now != before) {
            seen += 1;
            if (io.stat(now) == nil) {
                # FlightGear names the file before it is written, and names it even when the capture
                # fails (/sim/signals/screenshot false): wait up to 3 s for it, then keep no picture
                if (seen < 6) return;
                logprint(LOG_ALERT, "mga-career: the screenshot was not saved (", now, "); photo kept without a picture");
                t.stop();
                write();
                return;
            }
            t.stop();
            var name = sprintf("%s-%s-%s%s", fileStamp(line.real_local), tag,
                               rec.grade, substr(now, size(now) - 4) == ".jpg" ? ".jpg" : ".png");
            var err = [];
            call(func {
                os.path.new(exportDir() ~ "/photos/x").create_dir();
                var data = io.readfile(now);
                var fh = io.open(exportDir() ~ "/photos/" ~ name, "wb");
                io.write(fh, data);
                io.close(fh);
                line.file = "photos/" ~ name;
            }, [], nil, nil, err);
            if (size(err)) logprint(LOG_ALERT, "mga-career: could not copy the photo: ", err[0]);
            write();
            if (line.file != nil) rememberPhoto(line.file, line.grade, line.subject, line.real_local);
        } elsif (tries >= 20) {    # 10 s and no new screenshot: keep the line without a picture
            t.stop();
            write();
        }
    });
    append(photoTimers, t);
    if (size(photoTimers) > 20) photoTimers = subvec(photoTimers, 1);
    t.start();
};

var finish = func(why) {
    if (hunt == nil) return;
    bfTimer.stop();
    lastTick = nil;
    var best = hunt.best;
    var paid = (best != nil and best.cents > 0) ? best.cents : 0;
    var res = {schema: "mga-career-mission/1", mission: "bigfoot-photo-hunt", started_utc: hunt.startedUtc,
               finished_utc: utcStamp(), outcome: why, aircraft: getprop("/sim/aircraft") or "",
               pilot: getprop("/sim/multiplay/callsign") or "", ruckus: hunt.ruckus,
               bigfoot: {lat: hunt.lat, lon: hunt.lon, walked_m: hunt.moved},
               photos: hunt.photos, best_grade: best == nil ? nil : best.grade, paid_cents: paid,
               career_on: jb(enabled())};
    var err = [];
    call(func {
        os.path.new(exportDir() ~ "/x").create_dir();
        var fh = io.open(exportDir() ~ "/missions.jsonl", "a");
        io.write(fh, json(res) ~ "\n");
        io.close(fh);
    }, [], nil, nil, err);
    if (size(err)) logprint(LOG_ALERT, "mga-career: could not write missions.jsonl: ", err[0]);
    if (paid > 0 and enabled())
        post("mission", paid, sprintf("Bigfoot photo hunt: %s photo, %d ft", best.grade, best.range_m * M2FT),
             {mission: "bigfoot-photo-hunt", grade: best.grade});
    if (hunt.model != nil) hunt.model.remove();
    hunt = nil;
    bfN.setValue("active", 0);
    status(why);
    tell(sprintf("Bigfoot hunt over (%s). %s", why, paid > 0 ? (enabled() ? "Paid " ~ money(paid) ~ "." : "Career is off, so no pay.") : "No pay."), 8);
};
var abort = func finish("called off");
