# mga-wildlife: Santa's plane pulled by Rudolph and eight reindeer (fgfs-mga, GPL-2.0-or-later), 2026-12-25.
# The user's Christmas Easter egg, not an animal and not biology. Loaded into namespace mgaWildlife_santa after
# wildlife.nas; wildlife.nas calls update() every frame and shift() when its local frame re-centres.
#
# On Christmas Eve and Christmas Day (December 24 and 25, the sim's local date) the team crosses in front of
# you about every 4 minutes: it comes in from 1.5 km off to one side, passes 400 m ahead of you and 60 m above
# (150 m above the ground at least; aimed at where you will be, your track held), and flies on out of sight.
# The Wildlife window's Test Santa's plane button sends one pass on any day. /sim/mga-wildlife/santa = 0 turns
# the passes off. Rudolph's nose follows mga-seasons' Red nose switch (/sim/mga-seasons/red-nose/enabled; on
# when never set), as the deer's noses do.
# 40 m/s (78 kt) is the plane's speed through the air: a classic two-seat trainer of its size stalls at about
# 40 kt with the engine off, so pulled at 78 kt it flies (ENGINEERING ESTIMATE). It is not a strike hazard: it
# passes clear of you and nothing here hits the aircraft.

var W = nil;
var ROOT = "/sim/mga-wildlife";
var D2R = math.pi / 180; var R2D = 180 / math.pi;
var SPEED = 40.0;            # m/s through the air
var AHEAD_M = 400.0;         # how far ahead of you it crosses
var ABOVE_M = 60.0;          # how far above you it crosses
var MIN_AGL_M = 150.0;       # and never lower than this above the ground under you
var START_M = 1500.0;        # where it comes in from, off to one side
var EVERY_S = 240.0;         # a pass about every 4 minutes on the days
var GALLOP_HZ = 1.6;         # strides a second
var GALLOP_DEG = 32.0;
var run = nil;               # {x, y, z, dx, dy, hdg, t, test}
var slot = nil;
var t_next = 30.0;           # the first pass of a flight comes after half a minute
var passes = 0;
var told = 0;
var christmas = 0;
var t_check = 0;
var phase = 0;

var on = func { var v = getprop(ROOT ~ "/santa"); v == nil or v };
var nose_on = func { var v = getprop("/sim/mga-seasons/red-nose/enabled"); v == nil or v };
var check_date = func {
    var ymd = W.ground.local_date(getprop("/sim/time/utc/year") or 2000, getprop("/sim/time/utc/month") or 1,
                                  getprop("/sim/time/utc/day") or 1, getprop("/sim/time/utc/day-seconds") or 0,
                                  getprop("/sim/time/local-offset") or 0);
    var c = ymd[1] == 12 and (ymd[2] == 24 or ymd[2] == 25);
    if (c and !christmas) logprint(LOG_INFO, "mga-wildlife: holiday christmas (Santa's plane pulled by reindeer)");
    christmas = c;
    setprop(ROOT ~ "/holiday/christmas", christmas);
};

var end_run = func {
    if (slot != nil) W.free_slot("santa", slot);
    slot = nil; run = nil;
    setprop(ROOT ~ "/santa-plane/active", 0);
};
var clear_all = func end_run();
var shift = func(d) { if (run != nil) { run.x -= d[0]; run.y -= d[1]; } };

# A pass across your path. ac is wildlife.nas' aircraft state (local frame, metres; x east, y north).
var start_pass = func(ac, test = 0) {
    if (run != nil) end_run();
    slot = W.take_slot("santa");
    if (slot == nil) return 0;
    var h = ac.hdg * D2R;
    var fx = math.sin(h); var fy = math.cos(h);          # ahead
    var rx = math.cos(h); var ry = -math.sin(h);          # to the right
    var side = math.mod(passes, 2) ? -1 : 1;               # from the right (1), then the left (-1), in turn; not
                                                          # W.rand(), so the animals' scenario seed stays as it was
    # Aimed at where you will be when it crosses (your speed over the ground held), so it crosses AHEAD_M
    # in front of you then, not in front of where you were.
    var T = START_M / SPEED;
    var cx = ac.pos[0] + ac.vel[0] * T + fx * AHEAD_M; var cy = ac.pos[1] + ac.vel[1] * T + fy * AHEAD_M;
    var ground = ac.pos[2] - ac.agl;
    var z = math.max(math.max(ac.pos[2], ac.pos[2] + ac.vel[2] * T) + ABOVE_M, ground + MIN_AGL_M);
    var dx = -rx * side; var dy = -ry * side;
    run = { x: cx - dx * START_M, y: cy - dy * START_M, z: z, dx: dx, dy: dy,
            hdg: math.mod(math.atan2(dx, dy) * R2D + 360, 360), t: 2 * START_M / SPEED, test: test };
    passes += 1;
    setprop(ROOT ~ "/santa-plane/passes", passes);
    setprop(ROOT ~ "/santa-plane/active", 1);
    logprint(LOG_INFO, sprintf("mga-wildlife: Santa's plane pass %d from the %s, %d m ahead, %d m up%s", passes,
                               side > 0 ? "right" : "left", AHEAD_M, z - ground, test ? " (test)" : ""));
    if ((test or !told) and W.p("announce-strikes", 1)) {
        gui.popupTip(sprintf("Santa's plane, pulled by Rudolph and the team, crossing from the %s ahead of you",
                             side > 0 ? "right" : "left"), 5);
        told = 1;
    }
    return 1;
};
# Public: the Wildlife window's Test Santa's plane button (any day).
var test_ahead = func {
    if (W.anchor == nil) W.aircraft_state();
    return start_pass(W.aircraft_state(), 1);
};

var draw = func(dt) {
    var n = props.globals.getNode(W.slot_root("santa", slot));
    var gp = W.to_geo([run.x, run.y, run.z]);
    phase = math.mod(phase + dt * GALLOP_HZ, 1.0);
    var g = GALLOP_DEG * math.sin(2 * math.pi * phase);
    n.setValues({ "latitude-deg": gp[0], "longitude-deg": gp[1], "elevation-ft": gp[2] / W.FT,
                  "heading-deg": run.hdg, "pitch-deg": 0, "roll-deg": 0, "visible": 1,
                  "red-nose": nose_on() ? 1 : 0,
                  # fore legs reach forward as the hind legs push back (positive swings a foot forward), then the other way; two sets of legs
                  # out of step (tools/santa_models.py)
                  "gallop-fore-0": g, "gallop-hind-0": -g, "gallop-fore-1": -g, "gallop-hind-1": g });
};

var update = func(ac, dt) {
    if (W == nil) return;
    t_check -= dt;
    if (t_check <= 0) { check_date(); t_check = 10; }
    if (run != nil) {
        run.x += run.dx * SPEED * dt; run.y += run.dy * SPEED * dt;
        run.t -= dt;
        if (run.t <= 0) { end_run(); return; }
        draw(dt);
        var ex = run.x - ac.pos[0]; var ey = run.y - ac.pos[1];
        setprop(ROOT ~ "/santa-plane/distance-m", int(math.sqrt(ex * ex + ey * ey)));
        return;
    }
    if (!christmas or !on()) return;
    t_next -= dt;
    if (t_next <= 0) { start_pass(ac, 0); t_next = EVERY_S; }
};
var init = func(w) { W = w; };
