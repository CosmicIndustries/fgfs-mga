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
    return {elev: g[0], solid: solid};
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
        # the 2-minute board check: standing on the ground 45 m out, 8 deg right of the nose, in plain
        # sight through the windshield (at 20 deg the Warrior's compass hid him) and close enough for a
        # clear photo without zooming. close-m and close-deg change it.
        var cm = bfN.getValue("close-m") or 45;
        var cd = bfN.getValue("close-deg");
        if (cd == nil) cd = 8;
        spot = moveLatLon(lat0, lon0, hdg0 + cd, cm);
        bfN.setValue("test-stand", 1);
        bfN.setValue("test-hdg", math.fmod(hdg0 + cd + 540, 360));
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
            moved: 0, stand: bfN.getValue("test-stand") ? 1 : 0, startedUtc: utcStamp(), nextCall: 0, close: close};
    bfN.setValue("active", 1);
    status("searching");
    updateModel();
    if (close) {
        tell(sprintf("Bigfoot sighting! He %s, and now he's standing on the grass about %d ft away, at your %d o'clock. Ctrl-O takes his photo from the cockpit.",
                     hunt.ruckus, (bfN.getValue("close-m") or 45) * M2FT, clockOf(bearingDeg(lat0, lon0, hunt.lat, hunt.lon), hdg0)), 14);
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
        var n = props.Node.new({path: basePath ~ "/Models/bigfoot.ac", name: "mga-career Bigfoot",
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
    if (setting("screenshots", 1)) fgcommand("screen-capture");
    var rec = {utc: utcStamp(), grade: g.grade, cents: g.cents, range_m: pic.range_m, frame_fraction: pic.frame_fraction,
               x_deg: pic.x_deg, y_deg: pic.y_deg, fov_deg: hfov, agl_ft: getprop("/position/altitude-agl-ft"),
               ias_kt: getprop("/velocities/airspeed-kt")};
    append(hunt.photos, rec);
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
