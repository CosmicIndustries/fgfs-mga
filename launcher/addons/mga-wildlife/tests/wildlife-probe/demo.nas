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
    logprint(LOG_ALERT, "wildlife-probe: test swarm 350 m and flock 600 m ahead");
};
