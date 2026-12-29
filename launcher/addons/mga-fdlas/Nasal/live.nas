# mga-fdlas live detector: a light, in-flight version of the FDLAS event logic, for the
# landing monitor only. The reference analysis is the Python fdlas package (Open-FOQA), run on
# the recorded .jsonl afterwards; the two use the same event definitions and profile settings.
# Severity is shown as numbers and compared with your own landings this session. Where the
# aircraft's profile carries the type's landing-gear design limit (14 CFR 23.473(d) from its
# published weight and wing area, or 27.725 for helicopters), the sink rate is also shown as a
# share of that limit. Nothing is written to the aircraft. GPL-2.0-or-later.

var G0 = 9.80665;
var FPM = 196.850394;      # m/s -> ft/min
var M2FT = 3.2808399;
var MPS2KT = 1.94384449;
var R2D = 180 / math.pi;

var live = {
    reset: func {
        me.contact = nil;          # mains on the ground (1/0)
        me.airStart = nil;
        me.flight = 0;             # airborne long enough to be a flight
        me.tk = nil;               # takeoff roll in progress
        me.ld = nil;               # landing capture in progress
        me.lastT = nil;
        me.hist = [];              # [t, vs, nz] for the last 2 s
        me.cur = {nz: nil, nx: nil, ny: nil, p: nil, q: nil, r: nil, gs: nil, ias: nil};
        me.phase = "WAITING";
        me.peakNz = nil;
        if (!contains(me, "landings")) { me.landings = []; me.lastLanding = nil; me.lastTakeoff = nil; }
        me.publish();
    },

    resetPeaks: func { me.peakNz = nil; },

    # Publish a compact read-only telemetry view for Panel Studio and other
    # consumers. Numeric sentinels are paired with explicit validity flags;
    # consumers must never display an invalid value as a measured zero.
    publish: func {
        var n = fdlasN.getNode("live", 1);
        var put = func(key, value) {
            n.setBoolValue(key ~ "-valid", value != nil);
            n.setDoubleValue(key, value == nil ? 0 : value);
        };
        put("normal-g", me.cur.nz);
        put("longitudinal-g", me.cur.nx);
        put("lateral-g", me.cur.ny);
        put("roll-rate-dps", me.cur.p == nil ? nil : me.cur.p * R2D);
        put("pitch-rate-dps", me.cur.q == nil ? nil : me.cur.q * R2D);
        put("yaw-rate-dps", me.cur.r == nil ? nil : me.cur.r * R2D);
        put("groundspeed-kt", me.cur.gs == nil ? nil : me.cur.gs * MPS2KT);
        put("indicated-airspeed-kt", me.cur.ias == nil ? nil : me.cur.ias * MPS2KT);
        put("peak-normal-g", me.peakNz);
        n.setValue("phase", me.phase);
        n.setBoolValue("recording", recordingOn());
        n.setDoubleValue("samples", fdlasN.getValue("samples") or 0);

        var landing = me.lastLanding;
        n.setBoolValue("landing-valid", landing != nil);
        put("landing-peak-g", landing == nil ? nil : landing.peakNz);
        put("landing-sink-fpm", landing == nil or landing.sink == nil ? nil : landing.sink * FPM);
        put("landing-bounces", landing == nil ? nil : landing.bounces);
        n.setBoolValue("landing-touch-and-go", landing == nil ? 0 : landing.touchAndGo ? 1 : 0);

        var takeoff = me.lastTakeoff;
        n.setBoolValue("takeoff-valid", takeoff != nil);
        put("takeoff-distance-ft", takeoff == nil ? nil : takeoff.dist * M2FT);
        put("takeoff-liftoff-kt", takeoff == nil or takeoff.lofIas == nil ? nil : takeoff.lofIas * MPS2KT);
    },

    cfg: func(name, dflt) { return setting(name, dflt); },

    update: func(s) {
        var nz = s.az == nil ? nil : -s.az / G0;
        var nx = s.ax == nil ? nil : s.ax / G0;
        var ny = s.ay == nil ? nil : s.ay / G0;
        me.cur = {nz: nz, nx: nx, ny: ny, p: s.p, q: s.q, r: s.r, gs: s.gs, ias: s.ias};
        if (nz != nil and (me.peakNz == nil or nz > me.peakNz)) me.peakNz = nz;
        var dt = me.lastT == nil ? 0 : s.t - me.lastT;
        me.lastT = s.t;
        append(me.hist, [s.t, s.vs, nz]);
        while (size(me.hist) and me.hist[0][0] < s.t - 2) me.hist = subvec(me.hist, 1);

        # ground contact = any wheel loaded (a nose-wheel-only touch is a touchdown too)
        var c = s.onGround;
        if (c == nil) { me.phase = "NO GEAR DATA"; me.publish(); return; }
        var minAir = me.cfg("min-airborne-s", 5.0);
        var bounceWin = me.cfg("bounce-window-s", 6.0);
        var thr = me.cfg("takeoff-throttle", 0.6);
        var rollStart = me.cfg("roll-start-gs-kt", 3.0) * KT;
        var rolloutEnd = me.cfg("rollout-end-gs-kt", 10.0) * KT;
        var gs = s.gs or 0;

        if (c) {
            if (me.contact == 0) {                       # wheels back on
                if (me.flight) me.touchdown(s);
                elsif (me.tk != nil) me.tk.skips += 1;
            }
            me.contact = 1;
            # takeoff roll
            var th = s.throttle;
            var powered = th == nil or th >= thr;
            if (me.tk == nil and me.ld == nil and powered and gs > rollStart)
                me.tk = {t0: s.t, dist: 0, rotIas: nil, skips: 0};
            elsif (me.tk != nil and !powered and gs < rolloutEnd * 2)
                me.tk = nil;                             # rejected / taxi power
            if (me.tk != nil) {
                me.tk.dist += gs * dt;
                if (me.tk.rotIas == nil and s.nose == 0) me.tk.rotIas = s.ias;
                me.phase = "TAKEOFF ROLL";
            }
            if (me.ld != nil) {
                me.ld.dist += gs * dt;
                if (me.ld.noseDelay == nil and s.nose) me.ld.noseDelay = s.t - me.ld.td;
                if (me.ld.noseFirst and me.ld.noseDelay == 0 and s.main) me.ld.noseDelay = me.ld.td - s.t;
                me.phase = "LANDING ROLLOUT";
                if (gs < rolloutEnd or (th != nil and th >= thr and s.t - me.ld.td > 1)) me.finishLanding(s, gs >= rolloutEnd);
            }
            if (me.tk == nil and me.ld == nil) me.phase = gs > 1 ? sprintf("TAXI %d kt", gs * MPS2KT) : "ON GROUND";
        } else {
            if (me.contact == 1) {                       # wheels just left
                me.airStart = s.t;
                me.liftoff = {ias: s.ias, pitch: s.pitch, gs: s.gs};
                if (me.ld != nil and s.t - me.ld.td <= bounceWin and !me.ld.closed) me.ld.bounces += 1;
            }
            me.contact = 0;
            if (!me.flight and me.airStart != nil and s.t - me.airStart >= minAir) {
                me.flight = 1;
                if (me.tk != nil) me.finishTakeoff();
                if (me.ld != nil) me.finishLanding(s, 1);  # it was a touch-and-go or go-around
            }
            me.phase = me.flight ? "AIRBORNE" : "LIFT-OFF";
        }
        if (me.ld != nil and !me.ld.closed) {
            if (s.t <= me.ld.td + 1.5) {
                if (nz != nil and (me.ld.peakNz == nil or nz > me.ld.peakNz)) me.ld.peakNz = nz;
                if (ny != nil and (me.ld.peakNy == nil or math.abs(ny) > me.ld.peakNy)) me.ld.peakNy = math.abs(ny);
            }
            if (s.t > me.ld.td + bounceWin) me.ld.closed = 1;
        }
        me.publish();
    },

    touchdown: func(s) {
        var sinkSum = 0; var n = 0; var pre = nil;
        foreach (var h; me.hist) {
            if (h[0] >= s.t - me.cfg("sink-window-s", 0.5) and h[0] < s.t and h[1] != nil) { sinkSum += h[1]; n += 1; }
            if (h[0] >= s.t - 0.5 and h[2] != nil and (pre == nil or h[2] > pre)) pre = h[2];
        }
        me.flight = 0;
        me.ld = {td: s.t, ias: s.ias, pitch: s.pitch, roll: s.roll, sink: n ? -sinkSum / n : nil,
                 peakNz: pre, peakNy: nil, bounces: 0, dist: 0, noseFirst: s.nose == 1 and s.main != 1, noseSame: s.nose == 1 and s.main == 1,
                 noseDelay: nil, closed: 0};
        if (s.nose == 1) me.ld.noseDelay = 0;
    },

    finishTakeoff: func {
        var tk = me.tk;
        me.tk = nil;
        me.lastTakeoff = {t: tk.t0, dist: tk.dist, rotIas: tk.rotIas, lofIas: me.liftoff.ias,
                          lofPitch: me.liftoff.pitch, skips: tk.skips};
        logprint(LOG_INFO, sprintf("mga-fdlas: takeoff roll %.0f ft, lift-off %s KIAS",
                 tk.dist * M2FT, me.liftoff.ias == nil ? "?" : sprintf("%.0f", me.liftoff.ias * MPS2KT)));
    },

    finishLanding: func(s, touchAndGo) {
        var ld = me.ld;
        me.ld = nil;
        ld.touchAndGo = touchAndGo;
        var others = [];
        foreach (var x; me.landings) if (x.peakNz != nil) append(others, x.peakNz);
        ld.compared = size(others);
        ld.rougherThan = 0;
        foreach (var o; others) if (ld.peakNz != nil and o < ld.peakNz) ld.rougherThan += 1;
        append(me.landings, ld);
        me.lastLanding = ld;
        var p = fdlasN.getNode("last-landing", 1);
        p.setValue("sim-time-s", ld.td);
        p.setValue("peak-nz-g", ld.peakNz);
        p.setValue("sink-rate-fpm", ld.sink == nil ? nil : ld.sink * FPM);
        p.setIntValue("bounces", ld.bounces);
        p.setBoolValue("nose-first", ld.noseFirst);
        p.setBoolValue("nose-with-mains", ld.noseSame);
        p.setBoolValue("touch-and-go", touchAndGo);
        var lim = (profile == nil or !contains(profile, "limitSink")) ? nil : profile.limitSink;
        ld.limitSink = lim;
        ld.limitPct = (lim == nil or ld.sink == nil) ? nil : ld.sink * FPM / lim * 100;
        p.setValue("limit-sink-fpm", lim);
        p.setValue("sink-pct-of-limit", ld.limitPct);
        logprint(LOG_INFO, sprintf("mga-fdlas: landing peak %.2f g, sink %s ft/min, bounces %d",
                 ld.peakNz or 0, ld.sink == nil ? "?" : sprintf("%.0f", ld.sink * FPM), ld.bounces));
    },
};
live.reset();
