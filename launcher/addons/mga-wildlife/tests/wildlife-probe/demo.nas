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
    logprint(LOG_ALERT, "wildlife-probe: test swarm 350 m, flock 600 m, deer 380 m and 450 m ahead");
};
