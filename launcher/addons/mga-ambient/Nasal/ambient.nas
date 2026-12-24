# mga-ambient player: real recordings of rain, wind, birds, insects, frogs and distant traffic, at the level
# model.nas works out from the sim's weather, time, season, place and height (fgfs-mga, GPL-2.0-or-later),
# 2026-12-24. Loaded into namespace mgaAmbient; model.nas is mgaAmbient_model.
#
# How it plays without gaps: each layer has two of FlightGear's sample queues (fgcommand play-audio-sample),
# A and B. Every clip has a sine fade over its whole length and is a little shorter than LEN; A starts one every
# LEN seconds and B the same half a LEN later, by the wall clock, so the two always overlap and their power
# sums to a steady level (sin^2 + cos^2 = 1). A queue's volume property is live, so a level change (a view
# change, rain starting) is heard at once instead of waiting for the next clip. Clips are not positioned: they
# play at the listener, like being in the middle of the sound.
#
# So a loop never comes round the same way twice: a layer plays its clips in a shuffled order (each once
# before any repeats, never the same one twice running), each clip a little louder or softer than the last
# (WOBBLE_DB either way, smoothed by the cross-fade), and the cutter made the steady layers' clips a touch
# faster or slower each (tools/build_sounds.py). Too small to hear as a change; enough that no pattern repeats.

var M = mgaAmbient_model;
var ROOT = "/sim/mga-ambient";
var base = "";
var layers = {};           # name -> Layer
var habitat = { unknown: 1.0 };
var hab_points = [];       # [lat, lon] still to sample this round
var hab_counts = {};
var last_state_t = -1e9;
var last_hab_t = -1e9;
var last_inside = -1;
var targets = {};          # name -> gain
var started = 0;
var timer = nil;
var WOBBLE_DB = 0.75;
var airfield = 0;          # share of the habitat samples on airport pavement or airport ground
var events_now = {};       # name -> { per_h, why } from M.events
var event_layers = {};     # name -> EventLayer

var Layer = {
    new: func(name, len_s, files) {
        var me = { parents: [Layer], name: name, len: len_s, files: files, side: 0, next_t: 0, last: -1, bag: [],
                   gain: 0, qs: ["mga-ambient-" ~ name ~ "-a", "mga-ambient-" ~ name ~ "-b"] };
        foreach (var q; me.qs) {
            setprop("/sim/sound/" ~ q ~ "/enabled", 1);
            setprop("/sim/sound/" ~ q ~ "/volume", 0);
        }
        return me;
    },
    pick: func {
        var n = size(me.files);
        if (n == 1) return me.files[0];
        if (!size(me.bag)) {                       # a new shuffled round of every clip
            for (var k = 0; k < n; k += 1) append(me.bag, k);
            for (var k = n - 1; k > 0; k -= 1) {
                var j = int(rand() * (k + 1));
                if (j > k) j = k;
                var t = me.bag[k]; me.bag[k] = me.bag[j]; me.bag[j] = t;
            }
            if (me.bag[0] == me.last) {             # never the same clip twice running across rounds
                var t = me.bag[0]; me.bag[0] = me.bag[n - 1]; me.bag[n - 1] = t;
            }
        }
        var i = me.bag[0];
        me.bag = subvec(me.bag, 1);
        me.last = i;
        return me.files[i];
    },
    set_gain: func(g) {
        me.gain = g;
        foreach (var q; me.qs) setprop("/sim/sound/" ~ q ~ "/volume", g);
    },
    tick: func(now, playing) {
        if (!playing or me.gain < 1e-4) { me.next_t = now; me.side = 0; return; }
        if (now < me.next_t) return;
        if (now - me.next_t > me.len / 2) me.next_t = now;          # fell behind (a stall): start over
        var wob = math.pow(10, (rand() * 2 - 1) * WOBBLE_DB / 20);
        var ok = fgcommand("play-audio-sample", props.Node.new({ path: base ~ "/Sounds", file: me.pick(),
                                                                 volume: wob, queue: me.qs[me.side] }));
        if (!ok) { setprop(ROOT ~ "/status", "FlightGear's sound is off or a clip is missing"); }
        me.side = 1 - me.side;
        me.next_t += me.len / 2;
    },
};

# A single distant sound now and then (a dog, voices on the field): one clip at a time on its own queue, at a
# random distance and direction; the sim's ground wind decides how it carries (model.nas wind_db). The level
# (cabin included) goes in the clip's own volume; the queue's volume only turns it off when sound is off or
# paused. A clip lasts a few seconds, so a view change is heard from the next one.
var EventLayer = {
    new: func(name, files) {
        var me = { parents: [EventLayer], name: name, files: files, bag: [], last: -1, busy_until: 0,
                   q: "mga-ambient-" ~ name, last_text: "" };
        setprop("/sim/sound/" ~ me.q ~ "/enabled", 1);
        setprop("/sim/sound/" ~ me.q ~ "/volume", 1);
        return me;
    },
    pick: Layer.pick,
    # per_h: how often; s: the state; trim: user's dB; dt: seconds since the last call. Returns 1 if it played.
    tick: func(now, dt, per_h, s, trim, playing) {
        setprop("/sim/sound/" ~ me.q ~ "/volume", playing ? 1 : 0);
        if (!playing or per_h <= 0 or now < me.busy_until) return 0;
        var scale = num(getprop(ROOT ~ "/test/event-rate-scale"), 1);   # tests only; 1 = real
        if (rand() >= per_h * scale * dt / 3600) return 0;
        var e = M.EVENTS[me.name];
        var d = math.sqrt(e.d_min * e.d_min + rand() * (e.d_max * e.d_max - e.d_min * e.d_min));   # even over the area
        var from = rand() * 360;                              # bearing from you to the source
        var wfrom = getprop("/environment/wind-from-heading-deg");   # the wind at the aircraft now
        var wind_to = math.mod(num(wfrom, 0) + 180, 360);
        var cos_down = math.cos((wind_to - (from + 180)) * D2R);   # +1: the wind blows from it to you
        var dba = M.event_dba(me.name, d, s.agl_m, cos_down, s.wind_mps, s.inside);
        if (dba < M.MIN_DBA) { me.busy_until = now + 2; return 0; }
        var g = M.gain(dba, trim);
        fgcommand("play-audio-sample", props.Node.new({ path: base ~ "/Sounds", file: me.pick(), volume: g, queue: me.q }));
        me.busy_until = now + 8;
        logprint(LOG_INFO, sprintf("mga-ambient: %s at %.0f m, %.0f dBA", me.name, d, dba));
        me.last_text = sprintf("last %.0f dBA, %.0f m %s", dba, d,
                               s.wind_mps < 1 ? "" : (cos_down > 0.5 ? "downwind" : (cos_down < -0.5 ? "upwind" : "across the wind")));
        return 1;
    },
};

var num = func(v, dflt) {
    if (v == nil) return dflt;
    var n = call(func(x) { x + 0 }, [v], nil, nil, var err = []);
    return size(err) ? dflt : n;
};

# Where the weather comes from (same wording as the Wildlife window).
var weather_source = func {
    if (!getprop("/environment/realwx/enabled")) return "set, not live";
    var m = props.globals.getNode("/environment/realwx/metar[0]");
    if (m == nil) return "live asked for, no report yet";
    var stn = m.getValue("station-id") or "";
    if (m.getValue("failure") or (m.getValue("time-to-live") or 0) <= 0)
        return "live asked for, no report" ~ (stn != "" ? " from " ~ stn : "");
    return "live" ~ (stn != "" ? " (" ~ stn ~ ")" : "");
};

# Habitat around you: scenery material at the aircraft and on rings at 300 m and 1 km, a few a frame.
var habitat_class = func(material) {    # same classes as mga-wildlife's activity.nas
    if (material == nil or material == "") return "unknown";
    var m = string.lc(material);
    var has = func(words) { foreach (var w; words) if (find(w, m) >= 0) return 1; return 0; };
    if (substr(m, 0, 3) == "pa_" or substr(m, 0, 3) == "pc_") return "barren";
    if (has(["airport"])) return "open";
    if (has(["marsh", "bog", "swamp", "wetland", "fen", "saline"])) return "wet";
    if (has(["ocean", "sea", "lake", "reservoir", "water", "river", "stream", "pond", "lagoon", "estuary"])) return "water";
    if (has(["town", "urban", "city", "built", "industrial", "commercial", "construction", "port", "transport",
             "dump", "cemetery", "garden", "greenspace", "tarmac", "asphalt", "concrete", "pavement", "taxiway",
             "runway", "freeway", "road", "railroad"])) return "built";
    if (has(["grass", "crop", "pasture", "field", "golf", "park", "orchard", "vineyard", "agric", "herb", "meadow"])) return "open";
    if (has(["forest", "wood", "rainforest"])) return "forest";
    if (has(["scrub", "shrub", "heath", "bush"])) return "scrub";
    if (has(["sand", "rock", "glacier", "ice", "snow", "lava", "dirt", "desert", "barren"])) return "barren";
    return "unknown";
};
var start_habitat_round = func {
    var c = geo.aircraft_position();
    hab_points = [[c.lat(), c.lon()]];
    foreach (var r; [300, 1000])
        for (var a = 0; a < 360; a += 45) {
            var p = geo.Coord.new(c).apply_course_distance(a, r);
            append(hab_points, [p.lat(), p.lon()]);
        }
    hab_counts = {};
};
var habitat_step = func(n) {
    while (n > 0 and size(hab_points)) {
        var p = pop(hab_points);
        var gi = geodinfo(p[0], p[1]);
        var mat = (gi != nil and gi[1] != nil and size(gi[1].names)) ? gi[1].names[0] : "";
        var cls = habitat_class(mat);
        hab_counts[cls] = (contains(hab_counts, cls) ? hab_counts[cls] : 0) + 1;
        if (is_airfield(mat)) hab_counts["_airfield"] = (contains(hab_counts, "_airfield") ? hab_counts["_airfield"] : 0) + 1;
        n -= 1;
        if (!size(hab_points)) {
            var tot = 0;
            foreach (var k; keys(hab_counts)) if (k != "_airfield") tot += hab_counts[k];
            var h = {};
            foreach (var k; keys(hab_counts)) if (k != "_airfield") h[k] = hab_counts[k] / tot;
            habitat = h;
            airfield = contains(hab_counts, "_airfield") ? hab_counts["_airfield"] / tot : 0;
            var txt = [];
            foreach (var k; sort(keys(h), func(a, b) h[b] - h[a])) append(txt, sprintf("%s %.0f%%", k, 100 * h[k]));
            setprop(ROOT ~ "/env/habitat", string.join(", ", txt));
        }
    }
};

# Airport pavement (pa_ and pc_ materials) and airport ground.
var is_airfield = func(material) {
    if (material == nil or material == "") return 0;
    var m = string.lc(material);
    if (substr(m, 0, 3) == "pa_" or substr(m, 0, 3) == "pc_") return 1;
    foreach (var w; ["airport", "taxiway", "runway", "tarmac"]) if (find(w, m) >= 0) return 1;
    return 0;
};

# The lowest cloud layer's top, ft: FlightGear stops its rain above it, so we do too.
var rain_top_ft = func {
    var best = nil;
    foreach (var l; props.globals.getNode("/environment/clouds", 1).getChildren("layer")) {
        var cov = l.getValue("coverage-type");
        var el = l.getValue("elevation-ft");
        if (el == nil or el <= 0 or cov == nil or cov >= 4) continue;   # coverage-type 4 = clear
        var top = el + (l.getValue("thickness-ft") or 0);
        if (best == nil or top < best) best = top;
    }
    return best;
};

var state = func {
    var sun_el = 90 - num(getprop("/sim/time/sun-angle-rad"), 0) * R2D;
    var lon = num(getprop("/position/longitude-deg"), 0);
    var utc_h = num(getprop("/sim/time/utc/hour"), 12) + num(getprop("/sim/time/utc/minute"), 0) / 60;
    var solar_h = math.mod(utc_h + lon / 15 + 48, 24);
    var agl_m = num(getprop("/position/altitude-agl-ft"), 0) * FT2M;
    var t_here = num(getprop("/environment/temperature-degc"), 15);
    # The wind FlightGear has at the aircraft now; near the ground that is the ground wind. Only higher up,
    # and only under the basic weather, the lowest boundary layer stands in for the wind down on the ground.
    # (/environment/config/boundary can still hold an earlier weather's wind after a change of weather, or
    # under Advanced Weather, which is how the board's wind stayed stormy after "Fair weather", Dec 24.)
    var wind_kt = getprop("/environment/wind-speed-kt");
    if (agl_m > 150) {
        var bl = getprop("/environment/config/boundary/entry[0]/wind-speed-kt");
        if (bl != nil and !getprop("/nasal/local_weather/enabled")) wind_kt = bl;
    }
    var top = rain_top_ft();
    var alt_ft = num(getprop("/position/altitude-ft"), 0);
    var internal = getprop("/sim/current-view/internal") ? 1 : 0;
    if (getprop(ROOT ~ "/cabin-open")) internal = 0;    # open cockpit or doors open: hear it as outside
    return {
        sun_el: sun_el, morning: solar_h < 12 ? 1 : 0,
        month: num(getprop("/sim/time/utc/month"), 6),
        temp_c: t_here + 0.0065 * agl_m,                 # standard lapse back down to the ground
        wind_mps: num(wind_kt, 0) * KT2MPS,
        rain_norm: num(getprop("/environment/rain-norm"), 0),
        raining_here: (top == nil or alt_ft < top) ? 1 : 0,
        agl_m: agl_m,
        airspeed_mps: num(getprop("/velocities/airspeed-kt"), 0) * KT2MPS,
        inside: internal,
        habitat: habitat,
        airfield: airfield,
    };
};

var publish = func(s, lv) {
    var n = props.globals.getNode(ROOT ~ "/env", 1);
    n.setValue("weather", weather_source());
    n.setValue("temp-c", s.temp_c);
    n.setValue("wind-kt", s.wind_mps / KT2MPS);
    n.setValue("rain-norm", s.rain_norm);
    n.setValue("sun-elevation-deg", s.sun_el);
    n.setValue("month", s.month);
    n.setValue("agl-ft", s.agl_m / FT2M);
    n.setValue("view", s.inside ? "inside (cabin closed)" : "outside");
    var lines = [];
    foreach (var k; sort(keys(lv), func(a, b) lv[b].dba - lv[a].dba))
        append(lines, sprintf("%-14s %3.0f dBA  %s%s", k, lv[k].dba, lv[k].why, contains(layers, k) ? "" : " (no recording)"));
    foreach (var k; sort(keys(events_now), cmp)) {
        var t = contains(event_layers, k) ? event_layers[k].last_text : "";
        append(lines, sprintf("%-14s %s%s%s", k, events_now[k].why, t != "" ? "; " ~ t : "",
                              contains(event_layers, k) ? "" : " (no recording)"));
    }
    var ln = props.globals.getNode(ROOT ~ "/now", 1);
    for (var i = 0; i < 8; i += 1)                 # fixed nodes: the window's live text stays bound to them
        ln.getNode("line[" ~ i ~ "]", 1).setValue(i < size(lines) ? lines[i] : "");
    ln.setValue("count", size(lines));
    ln.setValue("text", size(lines) ? string.join("\n", lines) : "nothing loud enough to hear");
};

var last_s = nil;
var last_err = "";
var last_err_t = 0;
var loaded_text = "";
var last_cabin = -1;
var last_trim = nil;
var last_on = "";
# Run one stage of the update. If it fails, say so in the window (Status line) and once in the log, and
# let the rest of the update go on, rather than leave the sound stuck where it was with the controls dead.
var guarded = func(stage, f, args, obj = nil) {
    call(f, args, obj, nil, var err = []);
    if (!size(err)) return 1;
    var msg = stage ~ ": " ~ err[0] ~ (size(err) > 2 ? sprintf(" (%s line %d)", err[1], err[2]) : "");
    setprop(ROOT ~ "/status", "problem in " ~ msg);
    if (msg != last_err) logprint(LOG_ALERT, "mga-ambient: problem in " ~ msg);
    last_err = msg;
    last_err_t = systime();
    return 0;
};
var refresh = func(on) {
    var s = state();
    var lv = on ? M.levels(s) : {};
    events_now = on ? M.events(s) : {};
    last_s = s;
    var trim = num(getprop(ROOT ~ "/trim-db"), 0);
    var t = {};
    var solo = getprop(ROOT ~ "/solo") or "all layers";      # Listen to: one layer alone, for checking by ear
    foreach (var k; keys(lv)) if (solo == "all layers" or solo == k) t[k] = M.gain(lv[k].dba, trim);
    if (solo != "all layers") foreach (var k; keys(events_now)) if (k != solo) delete(events_now, k);
    targets = t;
    publish(s, lv);
};
var ticks = 0;
var last_update_t = 0;
var update = func {
    var now = systime();
    if (!started) return;
    ticks += 1;
    if (math.mod(ticks, 20) == 0) setprop(ROOT ~ "/ticks", ticks);
    var on = getprop(ROOT ~ "/enabled") and getprop("/sim/sound/enabled") != 0;
    var paused = getprop("/sim/freeze/master") or getprop("/sim/sound/pause");
    if (size(hab_points)) guarded("ground survey", habitat_step, [2]);
    else if (now - last_hab_t > 20) { last_hab_t = now; guarded("ground survey", start_habitat_round, []); }
    var inside = getprop("/sim/current-view/internal") ? 1 : 0;
    var cabin = getprop(ROOT ~ "/cabin-open") ? 1 : 0;
    var trim_now = num(getprop(ROOT ~ "/trim-db"), 0);
    var on_now = (on ? 1 : 0) ~ (getprop(ROOT ~ "/solo") or "");     # a change of Listen to is heard at once too
    # A view change, or a change in the window (cabin, level, on/off), is heard at once.
    var snap = inside != last_inside or cabin != last_cabin or trim_now != last_trim or on_now != last_on;
    last_inside = inside; last_cabin = cabin; last_trim = trim_now; last_on = on_now;
    if (snap or now - last_state_t > 1.0) {
        last_state_t = now;
        # Work out the levels from the sim's state. If anything in it fails, say so in the window and the log
        # and fade out, rather than keep playing the last levels with the controls dead.
        if (!guarded("levels", refresh, [on])) { targets = {}; events_now = {}; }
        elsif (last_err != "" and now - last_err_t > 5) { last_err = ""; setprop(ROOT ~ "/status", loaded_text); }
    }
    var dt = last_update_t > 0 ? now - last_update_t : 0.05;
    last_update_t = now;
    var k = dt / 2.0; if (k > 1) k = 1;        # 2 s time constant otherwise
    foreach (var name; keys(layers)) {
        var L = layers[name];
        var tgt = contains(targets, name) ? targets[name] : 0;
        L.set_gain(snap ? tgt : L.gain + (tgt - L.gain) * k);
        guarded("playing " ~ name, L.tick, [now, on and !paused], L);
    }
    if (last_s != nil) {
        var trim = num(getprop(ROOT ~ "/trim-db"), 0);
        var inside_now = getprop(ROOT ~ "/cabin-open") ? 0 : inside;
        foreach (var name; keys(event_layers)) {
            var per_h = contains(events_now, name) ? events_now[name].per_h : 0;
            var st = last_s; st.inside = inside_now;
            guarded("playing " ~ name, event_layers[name].tick, [now, dt, per_h, st, trim, on and !paused], event_layers[name]);
        }
    }
};

var load_clips = func {
    var f = base ~ "/Sounds/clips.xml";
    var n = call(io.read_properties, [f], nil, nil, var err = []);
    if (size(err) or n == nil) {
        setprop(ROOT ~ "/status", "no recordings yet: run the Board window's Update (it downloads them)");
        return 0;
    }
    foreach (var l; n.getChildren("layer")) {
        var files = [];
        foreach (var c; l.getChildren("file")) append(files, c.getValue());
        var name = l.getValue("name");
        if (name == nil or !size(files)) continue;
        if (l.getValue("kind") == "event") event_layers[name] = EventLayer.new(name, files);
        else layers[name] = Layer.new(name, num(l.getValue("length-s"), 12), files);
    }
    loaded_text = sprintf("%d layers loaded", size(keys(layers)) + size(keys(event_layers)));
    setprop(ROOT ~ "/status", loaded_text);
    return size(keys(layers)) + size(keys(event_layers));
};

var start = func(addon_base) {
    base = addon_base;
    var n = load_clips();
    started = 1;
    start_habitat_round();
    timer = maketimer(0.05, update);     # kept in the namespace: a timer only a local holds can be collected
    timer.simulatedTime = 0;
    timer.start();
    logprint(LOG_ALERT, "mga-ambient: " ~ (getprop(ROOT ~ "/status") or ""));
};
