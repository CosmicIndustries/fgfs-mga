# mga-fdlas recorder: the FlightGear adapter for FDLAS. GPL-2.0-or-later.
#
# Reads the property tree only, never writes to the aircraft, and appends one canonical FDLAS
# v0.1 record per sample (JSON Lines) to $FG_HOME/Export/fdlas/<start>-<aircraft>.jsonl, with a
# .meta.json sidecar holding the FlightGear version, aircraft, profile and property map.
# Body axes are FRD. Accelerations are the FDM's pilot-station specific force (what an
# accelerometer at the pilot's seat would read), converted from ft/s^2 to m/s^2 unchanged.
# Loaded by addon-main.nas into the mgaFdlas namespace.

var FT = 0.3048;
var KT = 0.514444;
var D2R = math.pi / 180;
var ADAPTER = "mga-fdlas 0.2.0";

var fdlasN = props.globals.getNode("/sim/fdlas", 1);
var profile = nil;          # {key, name, gear: [{index, role}], detect: {...}}
var fh = nil;               # open .jsonl file
var filePath = "";
var buf = [];
var lastT = nil;
var lastFlush = 0;
var t0 = nil;
var count = 0;
var recordingOn = func { return getprop("/sim/fdlas/recording") ? 1 : 0; };

# Property map: one place, also written to the sidecar.
var P = {
    t: "/sim/time/elapsed-sec",
    lat: "/position/latitude-deg",
    lon: "/position/longitude-deg",
    alt_ft: "/position/altitude-ft",
    agl_ft: "/position/altitude-agl-ft",
    gs_kt: "/velocities/groundspeed-kt",
    ias_kt: "/instrumentation/airspeed-indicator/indicated-speed-kt",
    ias_fallback_kt: "/velocities/airspeed-kt",
    vs_fps: "/velocities/vertical-speed-fps",
    ax_fps2: "/accelerations/pilot/x-accel-fps_sec",
    ay_fps2: "/accelerations/pilot/y-accel-fps_sec",
    az_fps2: "/accelerations/pilot/z-accel-fps_sec",
    p_dps: "/orientation/roll-rate-degps",
    q_dps: "/orientation/pitch-rate-degps",
    r_dps: "/orientation/yaw-rate-degps",
    roll_deg: "/orientation/roll-deg",
    pitch_deg: "/orientation/pitch-deg",
    hdg_deg: "/orientation/heading-deg",
    throttle: "/controls/engines/engine[0]/throttle",
    flaps: "/controls/flight/flaps",
};

# --------------------------------------------------------------- profiles

var readProfile = func(path) {
    var n = io.read_properties(path);
    if (n == nil) return nil;
    var key = split(".", io.basename(path))[0];
    var out = {key: key, name: n.getValue("name") or key, match: [], gear: [], detect: {}};
    foreach (var m; n.getChildren("match")) append(out.match, m.getValue());
    foreach (var g; n.getChildren("gear"))
        append(out.gear, {index: g.getValue("index"), role: g.getValue("role"), column: g.getValue("column")});
    var d = n.getNode("detect");
    if (d != nil) foreach (var c; d.getChildren()) out.detect[c.getName()] = c.getValue();
    # the type's published landing-gear design limit (fleet profiles, from launcher/fleet-specs)
    var r = n.getNode("reference");
    out.limitSink = r == nil ? nil : r.getValue("limit-sink-fpm");
    out.limitSource = r == nil ? "" : (r.getValue("limit-sink-source") or "");
    return out;
};

var pickProfile = func(base) {
    var dir = base ~ "/config/aircraft";
    var all = {};
    var files = directory(dir);
    if (files == nil) files = [];
    foreach (var f; files) {
        if (size(f) < 5 or substr(f, size(f) - 4) != ".xml") continue;
        var p = readProfile(dir ~ "/" ~ f);
        if (p != nil) all[p.key] = p;
    }
    var want = fdlasN.getValue("profile") or "";
    if (want != "" and contains(all, want)) return all[want];
    # the longest matching prefix wins, so the Archer's own profile beats the broader PA-28 one
    var id = string.lc(getprop("/sim/aircraft") or "");
    var best = nil; var bestLen = 0;
    foreach (var k; sort(keys(all), cmp)) {
        foreach (var m; all[k].match) {
            var lm = string.lc(m);
            if (size(id) >= size(lm) and substr(id, 0, size(lm)) == lm and size(lm) > bestLen) { best = all[k]; bestLen = size(lm); }
        }
    }
    if (best != nil) return best;
    if (contains(all, "generic")) return all["generic"];
    return {key: "generic", name: "Generic aircraft", match: [],
            gear: [{index: 0, role: "main"}, {index: 1, role: "main"}, {index: 2, role: "main"}],
            detect: {}, limitSink: nil, limitSource: ""};
};

var setting = func(name, dflt) {
    var v = (profile != nil and contains(profile.detect, name)) ? profile.detect[name] : nil;
    return (v == nil) ? dflt : v;
};

# --------------------------------------------------------------- JSON helpers

var jnum = func(v, fmt = "%.6g") {
    if (v == nil) return "null";
    v = num(v);
    if (v == nil or v != v) return "null";
    return sprintf(fmt, v);
};
var jbool = func(v) { return v == nil ? "null" : (v ? "true" : "false"); };
var jstr = func(s) {
    s = s ~ "";
    var out = "";
    for (var i = 0; i < size(s); i += 1) {
        var c = s[i];
        if (c == 34 or c == 92) out ~= "\\" ~ chr(c);     # " and backslash
        elsif (c < 32) out ~= " ";
        else out ~= chr(c);
    }
    return '"' ~ out ~ '"';
};
var mul = func(v, k) { return v == nil ? nil : v * k; };

# --------------------------------------------------------------- one sample

var sample = func {
    var t = getprop(P.t);
    if (t == nil) return nil;
    var ias = getprop(P.ias_kt);
    if (ias == nil) ias = getprop(P.ias_fallback_kt);
    var gear = [];
    var mainOn = nil; var noseOn = nil;
    foreach (var g; profile.gear) {
        var w = getprop("/gear/gear[" ~ g.index ~ "]/wow");
        if (w != nil) w = w ? 1 : 0;
        append(gear, {index: g.index, role: g.role, wow: w});
        if (w == nil) continue;
        if (g.role == "nose") noseOn = (noseOn or 0) or w;
        else mainOn = (mainOn or 0) or w;
    }
    var onGround = nil;
    if (mainOn != nil or noseOn != nil) onGround = (mainOn or 0) or (noseOn or 0);
    return {
        t: t,
        utc_ns: systime() * 1e9,
        lat: getprop(P.lat), lon: getprop(P.lon),
        alt_m: mul(getprop(P.alt_ft), FT), agl_m: mul(getprop(P.agl_ft), FT),
        gs: mul(getprop(P.gs_kt), KT), ias: mul(ias, KT), vs: mul(getprop(P.vs_fps), FT),
        ax: mul(getprop(P.ax_fps2), FT), ay: mul(getprop(P.ay_fps2), FT), az: mul(getprop(P.az_fps2), FT),
        p: mul(getprop(P.p_dps), D2R), q: mul(getprop(P.q_dps), D2R), r: mul(getprop(P.r_dps), D2R),
        roll: mul(getprop(P.roll_deg), D2R), pitch: mul(getprop(P.pitch_deg), D2R), hdg: mul(getprop(P.hdg_deg), D2R),
        throttle: getprop(P.throttle), flaps: getprop(P.flaps),
        gear: gear, main: mainOn, nose: noseOn, onGround: onGround,
    };
};

var vec3 = func(a, b, c) {
    if (a == nil or b == nil or c == nil) return nil;
    return "[" ~ jnum(a) ~ "," ~ jnum(b) ~ "," ~ jnum(c) ~ "]";
};

var record = func(s, dtNs) {
    var gearJ = [];
    foreach (var g; s.gear)
        append(gearJ, sprintf('{"index":%d,"role":%s,"wow":%s}', g.index, jstr(g.role), jbool(g.wow)));
    var fs = '"flight_state":{"on_ground":' ~ jbool(s.onGround)
        ~ ',"latitude_deg":' ~ jnum(s.lat, "%.8f") ~ ',"longitude_deg":' ~ jnum(s.lon, "%.8f")
        ~ ',"altitude_m":' ~ jnum(s.alt_m) ~ ',"height_agl_m":' ~ jnum(s.agl_m)
        ~ ',"ground_speed_mps":' ~ jnum(s.gs == nil ? nil : math.max(0, s.gs))
        ~ ',"indicated_airspeed_mps":' ~ jnum(s.ias == nil ? nil : math.max(0, s.ias))
        ~ ',"vertical_speed_mps":' ~ jnum(s.vs)
        ~ ',"gear":[' ~ string.join(",", gearJ) ~ ']'
        ~ ',"controls":{"throttle_norm":' ~ jnum(s.throttle) ~ ',"flaps_norm":' ~ jnum(s.flaps) ~ '}}';
    var imu = "";
    var sf = vec3(s.ax, s.ay, s.az);
    var w = vec3(s.p, s.q, s.r);
    if (sf != nil or w != nil) {
        var parts = ['"frame":"body_frd"'];
        if (sf != nil) append(parts, '"accelerometer":{"specific_force_mps2":' ~ sf ~ '}');
        if (w != nil) append(parts, '"gyroscope":{"angular_rate_rad_s":' ~ w ~ '}');
        imu = ',"imu":{' ~ string.join(",", parts) ~ '}';
    }
    var att = vec3(s.roll, s.pitch, s.hdg);
    var der = att == nil ? "" :
        ',"derived":{"attitude_euler_rad":{"value":' ~ att
        ~ ',"frame":"body_from_local_level_zyx","method":"flightgear_property_tree"}}';
    var flags = ['"simulated"'];
    if (s.ias != nil and getprop(P.ias_kt) == nil) append(flags, '"ias_from_fdm_airspeed"');
    var q = '"quality":{"valid":true,"flags":[' ~ string.join(",", flags) ~ ']'
        ~ (dtNs != nil and dtNs >= 1 ? ',"sample_interval_ns":' ~ sprintf("%.0f", dtNs) : "") ~ '}';
    var tm = '"time":{"clock_id":' ~ jstr(fdlasN.getValue("session") or "fg")
        ~ ',"clock_source":"flightgear_simulation","timescale":"SIMULATION"'
        ~ ',"source_timestamp_ns":' ~ sprintf("%.0f", math.max(0, s.t) * 1e9)
        ~ ',"simulation_time_s":' ~ sprintf("%.4f", s.t)
        ~ ',"mission_elapsed_s":' ~ sprintf("%.4f", math.max(0, s.t - t0))
        ~ ',"synchronization_state":"unsynchronized","mapping_method":"host_system_clock_at_sample"}';
    return '{"schema_version":"0.1","timestamp_ns":' ~ sprintf("%.0f", s.utc_ns)
        ~ ',"source":{"type":"flightgear","id":' ~ jstr(fdlasN.getValue("session") or "fg")
        ~ ',"adapter_version":' ~ jstr(ADAPTER) ~ '}'
        ~ ',"aircraft":{"model":' ~ jstr(getprop("/sim/aircraft") or "?")
        ~ ',"configuration_id":' ~ jstr(profile.key) ~ '}'
        ~ ',' ~ fs ~ imu ~ der ~ ',' ~ q ~ ',' ~ tm ~ '}';
};

# --------------------------------------------------------------- files

var exportDir = func { return getprop("/sim/fg-home") ~ "/Export/fdlas"; };

var closeFile = func {
    if (fh == nil) return;
    flush();
    io.close(fh);
    fh = nil;
    logprint(LOG_INFO, "mga-fdlas: closed ", filePath, " (", count, " samples)");
};

var flush = func {
    if (fh == nil or !size(buf)) return;
    io.write(fh, string.join("", buf));
    io.flush(fh);
    buf = [];
};

var openFile = func {
    closeFile();
    var dir = exportDir();
    os.path.new(dir ~ "/x").create_dir();
    var r = [getprop("/sim/time/real/year"), getprop("/sim/time/real/month"), getprop("/sim/time/real/day"),
             getprop("/sim/time/real/hour"), getprop("/sim/time/real/minute"), getprop("/sim/time/real/second")];
    var stamp = sprintf("%04d%02d%02d-%02d%02d%02d", r[0] or 0, r[1] or 0, r[2] or 0, r[3] or 0, r[4] or 0, r[5] or 0);
    var ac = getprop("/sim/aircraft") or "aircraft";
    var session = stamp ~ "-" ~ ac;
    fdlasN.setValue("session", session);
    filePath = dir ~ "/" ~ session ~ ".jsonl";
    fh = io.open(filePath, "w");
    count = 0;
    lastT = nil;
    t0 = getprop(P.t) or 0;
    fdlasN.setValue("file", filePath);
    # sidecar: provenance the per-sample records don't carry
    var pm = [];
    foreach (var k; sort(keys(P), cmp)) append(pm, jstr(k) ~ ":" ~ jstr(P[k]));
    var gm = [];
    foreach (var g; profile.gear) append(gm, sprintf('{"index":%d,"role":%s}', g.index, jstr(g.role)));
    var meta = io.open(dir ~ "/" ~ session ~ ".meta.json", "w");
    io.write(meta, '{"fdlas_schema":"0.1","adapter":' ~ jstr(ADAPTER)
        ~ ',"simulator":{"name":"FlightGear","version":' ~ jstr(getprop("/sim/version/flightgear") or "?")
        ~ ',"fdm":' ~ jstr(getprop("/sim/flight-model") or "?") ~ '}'
        ~ ',"aircraft":{"id":' ~ jstr(ac) ~ ',"description":' ~ jstr(getprop("/sim/description") or "") ~ '}'
        ~ ',"profile":{"key":' ~ jstr(profile.key) ~ ',"name":' ~ jstr(profile.name) ~ ',"gear":[' ~ string.join(",", gm) ~ ']}'
        ~ ',"airport":' ~ jstr(getprop("/sim/presets/airport-id") or "")
        ~ ',"runway":' ~ jstr(getprop("/sim/presets/runway") or "")
        ~ ',"rate_hz_max":' ~ jnum(fdlasN.getValue("rate-hz"))
        ~ ',"properties":{' ~ string.join(",", pm) ~ '}'
        ~ ',"notes":"Simulated state from the FlightGear property tree, not a physical sensor. Accelerations are FDM pilot-station specific force."}' ~ "\n");
    io.close(meta);
    logprint(LOG_INFO, "mga-fdlas: recording to ", filePath);
};

# --------------------------------------------------------------- per frame

var onFrame = func {
    if (getprop("/sim/replay/replay-state")) return;      # don't record replays
    var s = sample();
    if (s == nil) return;
    if (lastT != nil and s.t < lastT - 0.001) {             # simulator reset: new file
        if (recordingOn()) openFile();
        live.reset();
    }
    var rate = fdlasN.getValue("rate-hz") or 50;
    if (lastT != nil and s.t - lastT < 1 / rate - 1e-6) return;   # paused, or faster than the rate
    var dtNs = lastT == nil ? nil : (s.t - lastT) * 1e9;
    lastT = s.t;
    live.update(s);
    if (!recordingOn()) return;
    if (fh == nil) openFile();
    append(buf, record(s, dtNs) ~ "\n");
    count += 1;
    fdlasN.setIntValue("samples", count);
    if (s.t - lastFlush >= 1 or s.t < lastFlush) { flush(); lastFlush = s.t; }
};
