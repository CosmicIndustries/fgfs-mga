# mga-career mission: the fish passage survey at Juliette Dam on the Ocmulgee River (Georgia). A calm one: no
# timer, no score, no pay. Fly the river low and slow and photograph five spots from the cockpit (Ctrl-O) for a
# nature-like fish bypass on the east bank: the pool below the dam where fish gather, the bypass entrance, the
# bend through the floodplain, the exit above the dam, and the 1921 dam face, which the bypass leaves standing.
# When all five are in, the bypass is drawn on the ground: a winding channel with resting pools and a trail
# beside it, about 800 m long for the dam's 20 ft, a 1:131 slope (federal guidance for American shad: up to
# 1:30). It stays drawn on later flights near the dam. The route is laid out for the sim from the federal dam
# inventory, USGS's river map and OpenStreetMap's shorelines (tools/make_fishway.py), not an engineering design.
# GPL-2.0-or-later.

var fwN = careerN.getNode("fishway", 1);
var fw = nil;             # the rules and route (data/fishway.xml)
var survey = nil;         # the survey in progress
var bypassModel = nil;
var FW_NEAR_M = 15000;    # draw the bypass within this distance of the dam
var FW_FAR_M = 25000;     # and take it away beyond this

var fwLoad = func {
    careerN.removeChild("fishway-rules");
    var n = careerN.getNode("fishway-rules", 1);
    io.read_properties(basePath ~ "/data/fishway.xml", n);
    var site = n.getNode("site");
    # tests move the whole site (to the cloud bench's airport) with fishway/test-lat and test-lon
    var dlat = 0; var dlon = 0;
    var tl = fwN.getValue("test-lat");
    if (tl != nil) { dlat = tl - site.getValue("lat"); dlon = fwN.getValue("test-lon") - site.getValue("lon"); }
    var r = {name: site.getValue("name"), lat: site.getValue("lat") + dlat, lon: site.getValue("lon") + dlon,
             heightFt: site.getValue("height-ft"), year: site.getValue("year"), nid: site.getValue("nid"),
             length: n.getValue("length-m"), drop: n.getValue("drop-m"), limit: n.getValue("slope-limit"),
             width: n.getValue("width-m"), poolWidth: n.getValue("pool-width-m"),
             trailOff: n.getValue("trail-offset-m"), trailWidth: n.getValue("trail-width-m"),
             range: n.getValue("photo-range-m"), size: n.getValue("photo-size-m"), agl: n.getValue("photo-agl-ft"),
             stops: [], pools: [], path: []};
    foreach (var s; n.getChildren("stop"))
        append(r.stops, {name: s.getValue("name"), lat: s.getValue("lat") + dlat, lon: s.getValue("lon") + dlon});
    foreach (var p; n.getChildren("pool")) append(r.pools, p.getValue());
    foreach (var p; n.getChildren("p")) append(r.path, [p.getValue("lat") + dlat, p.getValue("lon") + dlon]);
    return r;
};

var fwStatus = func(s) { fwN.setValue("status", s); };
var surveyedBefore = func { return stateN.getValue("fishway-surveyed") ? 1 : 0; };

var fwStart = func {
    if (survey != nil) { tell(fwHint(), 8); return; }
    fw = fwLoad();
    survey = {t0: utcStamp(), done: [], photos: []};
    foreach (var s; fw.stops) append(survey.done, 0);
    fwN.setValue("active", 1);
    fwN.setValue("photographed", 0);
    var lat = getprop("/position/latitude-deg"); var lon = getprop("/position/longitude-deg");
    var d = distM(lat, lon, fw.lat, fw.lon) / NM;
    fwStatus("survey on");
    tell(sprintf("Fish passage survey at %s: photograph five spots for a fish bypass on the east bank (Ctrl-O, from the cockpit, within %.1f nm and below %d ft above the ground). No timer. The dam is %.0f nm away, bearing %03d.",
                 fw.name, fw.range / NM, fw.agl, d, bearingDeg(lat, lon, fw.lat, fw.lon)), 14);
};

var fwHint = func {
    if (survey == nil) return "No survey on. Career > Fish passage survey starts one.";
    var lat = getprop("/position/latitude-deg"); var lon = getprop("/position/longitude-deg");
    var best = nil; var bestD = 1e12; var left = 0;
    forindex (var i; fw.stops) {
        if (survey.done[i]) continue;
        left += 1;
        var d = distM(lat, lon, fw.stops[i].lat, fw.stops[i].lon);
        if (d < bestD) { bestD = d; best = i; }
    }
    if (best == nil) return "All five photographed.";
    var b = bearingDeg(lat, lon, fw.stops[best].lat, fw.stops[best].lon);
    return sprintf("%d to go. Nearest: %s, %.1f nm, bearing %03d (%s).", left, fw.stops[best].name, bestD / NM, b, dirWord(b));
};
var fwShowHint = func tell(fwHint(), 8);

# A survey photo: the spot nearest the middle of the picture that's in the frame, in range and not hidden.
var surveyPhoto = func {
    if (!getprop("/sim/current-view/internal")) { tell("Take the photo from the cockpit view (V to change views)."); return nil; }
    var eye = [getprop("/sim/current-view/viewer-lat-deg"), getprop("/sim/current-view/viewer-lon-deg"),
               (getprop("/sim/current-view/viewer-elev-ft") or 0) * FT2M];
    var att = [getprop("/orientation/heading-deg") or 0, getprop("/orientation/pitch-deg") or 0, getprop("/orientation/roll-deg") or 0];
    var offs = [getprop("/sim/current-view/heading-offset-deg") or 0, getprop("/sim/current-view/pitch-offset-deg") or 0,
                getprop("/sim/current-view/roll-offset-deg") or 0];
    var hfov = getprop("/sim/current-view/field-of-view") or 55;
    var aspect = (getprop("/sim/startup/ysize") or 768) / (getprop("/sim/startup/xsize") or 1024);
    var agl = getprop("/position/altitude-agl-ft") or 0;
    var pick = nil; var pickOff = 1e9; var why = "none of the five spots is in the picture";
    forindex (var i; fw.stops) {
        if (survey.done[i]) continue;
        var s = fw.stops[i];
        var g = geo.elevation(s.lat, s.lon);
        if (g == nil) continue;
        var pic = picture(eye, att, offs, hfov, aspect, [s.lat, s.lon, g + 2], fw.size);
        if (!pic.in_frame) continue;
        if (pic.range_m > fw.range) { why = sprintf("%s is in the picture but %.1f nm off: get within %.1f nm", s.name, pic.range_m / NM, fw.range / NM); continue; }
        if (blockedByGround(eye, [s.lat, s.lon, g + 2])) { why = s.name ~ " is behind the ground from here"; continue; }
        var off = math.sqrt(pic.x_deg * pic.x_deg + pic.y_deg * pic.y_deg);
        if (off < pickOff) { pickOff = off; pick = {i: i, pic: pic}; }
    }
    if (pick != nil and agl > fw.agl) { why = sprintf("you're %d ft above the ground: come down below %d ft for the survey", agl, fw.agl); pick = nil; }
    if (pick == nil) { tell("Photo: " ~ why ~ ".", 6); return nil; }
    var s = fw.stops[pick.i];
    survey.done[pick.i] = 1;
    var rec = {utc: utcStamp(), stop: s.name, range_m: pick.pic.range_m, x_deg: pick.pic.x_deg, y_deg: pick.pic.y_deg,
               fov_deg: hfov, agl_ft: agl, ias_kt: getprop("/velocities/airspeed-kt"), grade: "survey"};
    append(survey.photos, rec);
    var shot = setting("screenshots", 1);
    var lastShot = getprop("/sim/paths/screenshot-last") or "";
    if (shot) fgcommand("screen-capture");
    keepPhoto(rec, shot ? lastShot : nil, {mission: "fish-passage-survey", subject: "Juliette Dam: " ~ s.name, tag: "fishway-" ~ (pick.i + 1)});
    var n = 0; foreach (var d; survey.done) n += d;
    fwN.setValue("photographed", n);
    if (n == size(fw.stops)) { fwFinish("all five photographed"); return rec; }
    tell(sprintf("Got %s (%d of %d). %s", s.name, n, size(fw.stops), fwHint()), 8);
    return rec;
};

var fwFinish = func(why) {
    if (survey == nil) return;
    var res = {schema: "mga-career-mission/1", mission: "fish-passage-survey", started_utc: survey.t0, finished_utc: utcStamp(),
               outcome: why, aircraft: getprop("/sim/aircraft") or "", pilot: getprop("/sim/multiplay/callsign") or "",
               site: fw.name, photos: survey.photos, paid_cents: 0, career_on: jb(enabled())};
    var err = [];
    call(func {
        os.path.new(exportDir() ~ "/x").create_dir();
        var fh = io.open(exportDir() ~ "/missions.jsonl", "a");
        io.write(fh, json(res) ~ "\n");
        io.close(fh);
    }, [], nil, nil, err);
    if (size(err)) logprint(LOG_ALERT, "mga-career: could not write missions.jsonl: ", err[0]);
    var complete = why == "all five photographed";
    survey = nil;
    fwN.setValue("active", 0);
    fwStatus(why);
    if (!complete) { tell("Fish passage survey called off. Nothing lost: start it again any time.", 6); return; }
    stateN.setBoolValue("fishway-surveyed", 1);
    saveState();
    drawBypass();
    tell(sprintf("Survey done. The bypass is drawn on the east bank: %.0f m of winding channel with %d resting pools and a trail beside it, climbing the dam's %d ft at 1:%.0f (American shad can manage up to 1:%.0f). The dam stays standing.",
                 fw.length, size(fw.pools), fw.heightFt, fw.length / fw.drop, 1 / fw.limit), 14);
};
var fwAbort = func fwFinish("called off");

# ---- the bypass drawn on the ground (a model written to Export, draped on FlightGear's terrain)

# width of the channel at point i: wider at the resting pools
var fwWidth = func(i) {
    var w = fw.width;
    foreach (var c; fw.pools) w = mx(w, fw.width + (fw.poolWidth - fw.width) * math.exp(-((i - c) * (i - c)) / 6));
    return w;
};

# AC3D text for the channel, its pools and the trail. Vertices in metres from the first point; AC3D axes for a
# model at heading 0: x south, y up, z west. elev(lat, lon) gives the ground; nil when a tile isn't loaded.
var bypassAc = func(elev) {
    var p = fw.path; var n = size(p);
    var lat0 = p[0][0]; var lon0 = p[0][1];
    var e0 = elev(lat0, lon0);
    if (e0 == nil) return nil;
    var kx = 111320 * math.cos(lat0 * D2R); var ky = 111320;
    var xy = [];
    foreach (var q; p) append(xy, [(q[1] - lon0) * kx, (q[0] - lat0) * ky]);     # east, north
    var verts = []; var surfs = [];
    var vert = func(e, nn, up) { append(verts, sprintf("%.2f %.2f %.2f", -nn, up, -e)); return size(verts) - 1; };
    # a ribbon of points at offsets a..b (metres to the right of the direction of travel), on material m
    var ribbon = func(m, offA, offB, lift) {
        var row = [];
        for (var i = 0; i < n; i += 1) {
            var a = xy[i > 0 ? i - 1 : 0]; var b = xy[i < n - 1 ? i + 1 : n - 1];
            var dx = b[0] - a[0]; var dy = b[1] - a[1]; var L = math.sqrt(dx * dx + dy * dy) or 1;
            var rx = dy / L; var ry = -dx / L;                # to the right of travel (east-north)
            var oa = offA(i); var ob = offB(i);
            var pa = [xy[i][0] + rx * oa, xy[i][1] + ry * oa]; var pb = [xy[i][0] + rx * ob, xy[i][1] + ry * ob];
            var ga = elev(lat0 + pa[1] / ky, lon0 + pa[0] / kx); var gb = elev(lat0 + pb[1] / ky, lon0 + pb[0] / kx);
            if (ga == nil or gb == nil) return 0;
            append(row, [vert(pa[0], pa[1], ga - e0 + lift), vert(pb[0], pb[1], gb - e0 + lift)]);
        }
        for (var i = 0; i < n - 1; i += 1)
            append(surfs, sprintf("SURF 0x10\nmat %d\nrefs 4\n%d 0 0\n%d 0 0\n%d 0 0\n%d 0 0", m, row[i][0], row[i][1], row[i + 1][1], row[i + 1][0]));
        return 1;
    };
    var ok = ribbon(0, func(i) -fwWidth(i) / 2 - 1.2, func(i) fwWidth(i) / 2 + 1.2, 0.25)       # gravel and planted edge
         and ribbon(1, func(i) -fwWidth(i) / 2, func(i) fwWidth(i) / 2, 0.4)                    # the water
         and ribbon(2, func(i) -(fwWidth(i) - fw.width) / 2, func(i) (fwWidth(i) - fw.width) / 2, 0.45)   # pools' deep middle
         and ribbon(3, func(i) fwWidth(i) / 2 + fw.trailOff - fw.trailWidth / 2, func(i) fwWidth(i) / 2 + fw.trailOff + fw.trailWidth / 2, 0.3);   # trail
    if (!ok) return nil;
    var s = "AC3Db\n";
    s ~= "MATERIAL \"edge\" rgb 0.45 0.5 0.3  amb 0.45 0.5 0.3  emis 0 0 0  spec 0 0 0  shi 0  trans 0\n";
    s ~= "MATERIAL \"water\" rgb 0.18 0.36 0.42  amb 0.18 0.36 0.42  emis 0 0 0  spec 0.5 0.5 0.5  shi 60  trans 0\n";
    s ~= "MATERIAL \"pool\" rgb 0.08 0.2 0.28  amb 0.08 0.2 0.28  emis 0 0 0  spec 0.5 0.5 0.5  shi 60  trans 0\n";
    s ~= "MATERIAL \"trail\" rgb 0.7 0.6 0.45  amb 0.7 0.6 0.45  emis 0 0 0  spec 0 0 0  shi 0  trans 0\n";
    s ~= "OBJECT world\nkids 1\nOBJECT poly\nname \"fish-bypass\"\ncrease 45\nnumvert " ~ size(verts) ~ "\n";
    foreach (var v; verts) s ~= v ~ "\n";
    s ~= "numsurf " ~ size(surfs) ~ "\n";
    foreach (var f; surfs) s ~= f ~ "\n";
    return {ac: s ~ "kids 0\n", lat: lat0, lon: lon0, elev: e0};
};

var drawTries = 0;
var drawBypass = func {
    if (fw == nil) fw = fwLoad();
    if (bypassModel != nil) return 1;
    var m = bypassAc(func(lat, lon) geo.elevation(lat, lon));
    if (m == nil) {          # the ground isn't loaded there yet
        drawTries += 1;
        if (drawTries < 30) later(5, drawBypass);
        return 0;
    }
    drawTries = 0;
    var path = exportDir() ~ "/fishway-bypass.ac";
    var e = [];
    call(func { os.path.new(path).create_dir(); var fh = io.open(path, "w"); io.write(fh, m.ac); io.close(fh); }, [], nil, nil, e);
    if (size(e)) { logprint(LOG_ALERT, "mga-career: could not write the bypass model: ", e[0]); return 0; }
    bypassModel = geo.put_model(path, m.lat, m.lon, m.elev, 0);
    fwN.setValue("bypass-drawn", 1);
    logprint(LOG_INFO, "mga-career: fish bypass drawn at Juliette Dam (", size(fw.path), " points)");
    return 1;
};
var removeBypass = func {
    if (bypassModel != nil) { bypassModel.remove(); bypassModel = nil; }
    fwN.setValue("bypass-drawn", 0);
};

# after the survey, the bypass is there whenever you fly near the dam (fishway/test-draw=1 shows it
# without a survey, for the board check; nothing is saved)
var fwWatch = maketimer(10, func {
    if (!surveyedBefore() and !fwN.getValue("test-draw")) return;
    if (fw == nil) fw = fwLoad();
    var d = distM(getprop("/position/latitude-deg") or 0, getprop("/position/longitude-deg") or 0, fw.lat, fw.lon);
    if (d < FW_NEAR_M and bypassModel == nil) drawBypass();
    elsif (d > FW_FAR_M and bypassModel != nil) removeBypass();
});
fwWatch.simulatedTime = 0;

var fwInit = func {
    fw = fwLoad();
    fwN.setValue("active", 0);
    fwN.setValue("stops", size(fw.stops));
    fwWatch.start();
};

# Ctrl-O and Career > Take photo: the survey when it's on, otherwise the Bigfoot hunt
var bigfootPhoto = photo;
photo = func { return survey != nil ? surveyPhoto() : bigfootPhoto(); };
