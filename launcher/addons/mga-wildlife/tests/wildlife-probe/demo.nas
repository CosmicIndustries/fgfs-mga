# Bench-only: put one midge swarm on the takeoff path and one sparrow flock across it, so a bench flight
# exercises swarm crossings, splats and strikes whatever the season. Not part of mga-wildlife itself,
# which only places animals where their habitat and the real densities put them.
var go = func {
    var c = geo.aircraft_position();
    var hd = getprop("/orientation/heading-deg") or 0;
    var s = geo.Coord.new(c).apply_course_distance(hd, 350);
    mgaWildlife.place_swarm(s.lat(), s.lon(), 2.0, 2.0, 500);
    var f = geo.Coord.new(c).apply_course_distance(hd, 600);
    f.apply_course_distance(hd - 90, 120);
    mgaWildlife.place_flock(f.lat(), f.lon(), 8, 10, math.mod(hd + 90, 360));
    # Deer: a group of three grazing beside the runway 450 m ahead (they notice the takeoff roll and
    # flee), and one on the centreline 380 m ahead that never notices (to exercise the strike record).
    var d1 = geo.Coord.new(c).apply_course_distance(hd, 450);
    d1.apply_course_distance(hd + 90, 25);
    mgaWildlife.ground.place_test("deer", d1.lat(), d1.lon(), 3, math.mod(hd + 90, 360));
    var d2 = geo.Coord.new(c).apply_course_distance(hd, 380);
    var gid = mgaWildlife.ground.place_test("deer", d2.lat(), d2.lon(), 1, math.mod(hd + 90, 360));
    foreach (var a; mgaWildlife.ground.agents)
        if (a.gid == gid) {
            # never notices, and keeps grazing on the spot until the aircraft arrives (not left to chance)
            a.notice = 0; a.pos = mgaWildlife.to_local(d2.lat(), d2.lon(), a.pos[2]);
            a.state = "graze"; a.want_speed = 0; a.speed = 0; a.t_state = 600;
        }
    # Feral hogs: a sounder of five rooting 300 m ahead, 45 m left of the centreline; wild turkeys: a flock
    # of eight 250 m ahead, 35 m right, close enough that the takeoff roll flushes them.
    var h = geo.Coord.new(c).apply_course_distance(hd, 300);
    h.apply_course_distance(hd - 90, 45);
    mgaWildlife.ground.place_test("hog", h.lat(), h.lon(), 5, math.mod(hd - 90, 360));
    var t = geo.Coord.new(c).apply_course_distance(hd, 250);
    t.apply_course_distance(hd + 90, 35);
    mgaWildlife.ground.place_test("turkey", t.lat(), t.lon(), 8, math.mod(hd + 90, 360));
    # On Thanksgiving (sim date) one more turkey, unaware on the centreline 200 m ahead: it is pardoned, not struck.
    if (getprop("/sim/mga-wildlife/holiday/thanksgiving")) {
        var u = geo.Coord.new(c).apply_course_distance(hd, 200);
        var tg = mgaWildlife.ground.place_test("turkey", u.lat(), u.lon(), 1, math.mod(hd + 90, 360));
        foreach (var a; mgaWildlife.ground.agents)
            if (a.gid == tg) {
                a.notice = 0; a.pos = mgaWildlife.to_local(u.lat(), u.lon(), a.pos[2]);
                a.state = "graze"; a.want_speed = 0; a.speed = 0; a.t_state = 600;
            }
    }
    # Eastern cottontails: two feeding 150 m ahead, 25 m right of the centreline (none live in Hawaii).
    var r = geo.Coord.new(c).apply_course_distance(hd, 150);
    r.apply_course_distance(hd + 90, 25);
    mgaWildlife.ground.place_test("rabbit", r.lat(), r.lon(), 2, math.mod(hd - 90, 360));
    # Sea life (bench only; the bench flies at Honolulu): a humpback mother and calf 1.6 km ahead of the start,
    # 80 m right of the centreline, coming up to breathe as the climb-out passes low over them (they dive
    # early, and the 1,000 ft rule tip shows); a group of offshore dolphins 900 m ahead, 300 m left.
    var wpos = geo.Coord.new(c).apply_course_distance(hd, 1600);
    wpos.apply_course_distance(hd + 90, 80);
    var wg = mgaWildlife.marine.place_test("hawaii-humpback", wpos.lat(), wpos.lon());
    var dpos = geo.Coord.new(c).apply_course_distance(hd, 900);
    dpos.apply_course_distance(hd - 90, 300);
    var dg = mgaWildlife.marine.place_test("wna-offshore", dpos.lat(), dpos.lon());
    foreach (var a; mgaWildlife.marine.agents)
        if (a.gid == wg or a.gid == dg) { a.t = 2; if (a.gid == wg) a.n = 6; }
    # Vultures: one group of each circling 500 m ahead, 120 m up (none live where the bench flies).
    var v = geo.Coord.new(c).apply_course_distance(hd, 500);
    var gl = geodinfo(v.lat(), v.lon());
    var gh = gl == nil ? c.alt() : gl[0];
    mgaWildlife.soaring.place_test("tvulture", v.lat(), v.lon(), gh + 120);
    v.apply_course_distance(hd + 90, 300);
    mgaWildlife.soaring.place_test("bvulture", v.lat(), v.lon(), gh + 200);
    logprint(LOG_ALERT, "wildlife-probe: test swarm 350 m, flock 600 m, deer 380 m and 450 m ahead, hogs 300 m, turkeys 250 m, rabbits 150 m, humpbacks 1.6 km, dolphins 900 m, vultures 500 m ahead");
};

# Once after takeoff, about 60 m up: a turkey vulture gliding head-on into the climb-out, unaware of the
# aircraft (to exercise the bird strike record for vultures).
var head_on_done = 0;
var head_on = func {
    if (head_on_done) return;
    var agl = (getprop("/position/altitude-agl-ft") or 0) * 0.3048;
    if (agl < 60) return;
    head_on_done = 1;
    var gs = (getprop("/velocities/groundspeed-kt") or 0) * 0.5144;
    var vz = (getprop("/velocities/vertical-speed-fps") or 0) * 0.3048;
    var trk = getprop("/orientation/track-deg") or getprop("/orientation/heading-deg") or 0;
    mgaWildlife.soaring.place_head_on("tvulture", getprop("/position/latitude-deg"), getprop("/position/longitude-deg"),
        trk, getprop("/position/altitude-ft") * 0.3048, 250, gs + 10, vz);
    logprint(LOG_ALERT, sprintf("wildlife-probe: test turkey vulture head-on 250 m ahead at %.0f m AGL", agl));
};
