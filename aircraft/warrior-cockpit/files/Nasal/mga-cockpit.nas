# fgfs-mga Warrior cockpit items (GPL-2.0-or-later), installed into the FGAddon PA28 by
# aircraft/warrior-cockpit/install-warrior-cockpit.sh. Loaded as the Nasal namespace mgaCockpit.
#
# What it adds, all things a real PA-28 has:
#   - walkaround and cabin items with a state: seat belts and shoulder harness, seat backs, the seat belt
#     around the control wheel (holds the yoke, see pa28-fcs.xml), storm window, door top latch,
#     pitot and static drains, the stall warning lift detector on the left wing, tow bar,
#     wheel chocks and tie-downs (they hold the wheels, see the brake summers in pa28-fcs.xml)
#   - chocks and tie-down ropes drawn on the ramp, at the wheels and the wing and tail rings
#   - windshield and side window frost (outside) and fog (inside), from the real air, the sky,
#     the cabin heat and the defroster
#   - checks that remember they were done (annunciator test, stall warning, controls free and correct,
#     brakes, cockpit lighting, transponder), for the mga-checklist add-on
#   - landing gear that breaks: Systems/mga-gear-limits.xml decides when a leg meets the ground past its
#     certified limit; this file takes the broken leg away and marks the damage as the stock crash-stress.nas
#     does (a broken nose gear means a prop strike, which the stock engine system already stops the engine for)
# Properties: /controls/mga/... (things you set), /sim/mga-cockpit/... (what the plane works out).

var C = "/controls/mga/";
var S = "/sim/mga-cockpit/";

var bus = func { return getprop("/systems/electrical/bus/main") or 0; };
var running = func { return getprop("/engines/engine[0]/running") or 0; };
var tip = func(t) { gui.popupTip(t, 4); };

# ------------------------------------------------------------------ panel: daylight fill
# The sim draws the cockpit exposed for the bright view outside, so the panel in the glareshield's
# shade comes out near black on the dark finishes (the stock "wood" face measures 6 of 255 at noon
# on the bench, "white" 84). In the real airplane your eyes adjust to the panel. This stands in for
# that: a fill that follows the daylight (none with the sun below the horizon, full with it 10 deg up),
# strongest on the dark finishes. At night it is 0, so the panel lights and the flashlight still do it.
var FILL_MAX = 0.5;
var FINISH = {"wood": 1.0, "leather": 1.0, "white": 0.05};
var panel_fill_step = func {
	var day = (sun_elev() + 2) / 12;
	day = day < 0 ? 0 : (day > 1 ? 1 : day);
	var f = getprop("/options/panel-texture") or "white";
	var k = contains(FINISH, f) ? FINISH[f] : 0.6;
	setprop("/sim/mga-cockpit/daylight-fill", FILL_MAX * k * day);
};

# ------------------------------------------------------------------ cabin lights (aftermarket)
# A red LED map light (dimmable, like the clip-on and overhead LED lights owners add) lights the cabin
# through the same residual light the stock panel lights use, so it only shows once it is dark
# enough, as in the airplane. Red keeps night vision. The EL-wire pinstripe (off by default) runs
# under the glareshield lip and along the bottom of the panel; EL wire draws next to nothing and
# glows, it doesn't light the panel. The underglow (off by default, for fun; nothing like it is on a
# certified airplane) lights the ground under the belly with the nav lights and pulses with the strobes.
# All run off the main bus.
var ELWIRE = {"red": [1.0, 0.08, 0.05], "amber": [1.0, 0.45, 0.02], "aqua": [0.05, 0.9, 1.0], "violet": [0.6, 0.1, 1.0]};
var cabin_lights = func {
	var power = bus() >= 8 ? 1 : 0;
	var dim = func(p, d) { var v = getprop(p); return v == nil ? d : (v < 0 ? 0 : (v > 1 ? 1 : v)); };
	setprop("/sim/mga-cockpit/maplight-norm", (getprop("/controls/mga/maplight") ? 1 : 0) * power * dim("/controls/mga/maplight-dim", 0.5));
	var on = (getprop("/controls/mga/elwire") ? 1 : 0) * power;
	var c = ELWIRE[getprop("/controls/mga/elwire-color") or "red"] or ELWIRE["red"];
	var k = on * dim("/controls/mga/elwire-dim", 0.7);
	setprop("/sim/mga-cockpit/elwire-on", on);
	setprop("/sim/mga-cockpit/elwire-r", c[0] * k);
	setprop("/sim/mga-cockpit/elwire-g", c[1] * k);
	setprop("/sim/mga-cockpit/elwire-b", c[2] * k);
	# underglow: on with the nav lights, brighter on each strobe flash (underglow.xml); "nav" is red left, green right
	var u = getprop("/controls/mga/underglow-color") or "nav";
	var left = u == "nav" ? [1.0, 0.05, 0.03] : (ELWIRE[u] or ELWIRE["red"]);
	var right = u == "nav" ? [0.05, 1.0, 0.2] : left;
	forindex (var i; ["r", "g", "b"]) {
		setprop("/sim/mga-cockpit/underglow-left-" ~ ["r", "g", "b"][i], left[i]);
		setprop("/sim/mga-cockpit/underglow-right-" ~ ["r", "g", "b"][i], right[i]);
	}
	setprop("/sim/mga-cockpit/underglow-norm", (getprop("/controls/mga/underglow") ? 1 : 0) * power
		* (getprop("/controls/lighting/nav-lights") ? 1 : 0));
};

# ------------------------------------------------------------------ start state
# A ramp start (FlightGear --parkpos, which fgfs-mga --ramp uses) is the plane as it was left:
# chocked, tied down, control wheel secured with the seat belt, belts loose, preflight not done.
# A start anywhere else on the ground with the engine off and off every runway (a taxiway, the
# grass, a ramp by lat/lon) is a parked plane too: chocked, wheel secured, preflight not done, and
# tied down only if it sits on a parking spot (the rings are there). On a runway or in the air it is
# a plane somebody already got ready.
var ramp_start = func {
	var p = getprop("/sim/presets/parkpos") or "";
	if (getprop(S ~ "force-ramp")) p = "test";
	return p != "" and (getprop("/position/gear-agl-ft") or 0) < 2;
};

# Is pos on one of the runways (hash of FlightGear runway ghosts or hashes: lat/lon of the threshold,
# heading, length, width in metres)? Margin: 60 m before the threshold (blast pad, where a runway start
# can sit), 15 m past the end, 5 m past each edge.
var on_runway = func(pos, runways) {
	foreach (var id; keys(runways)) {
		var r = runways[id];
		var c = geo.Coord.new().set_latlon(r.lat, r.lon);
		var d = c.distance_to(pos);
		if (d > r.length + 100) continue;
		var a = (c.course_to(pos) - r.heading) * D2R;
		var along = d * math.cos(a);
		if (along >= -60 and along <= r.length + 15 and abs(d * math.sin(a)) <= r.width / 2 + 5) return id;
	}
	return nil;
};

var parked_start = func {
	if (getprop(S ~ "force-parked")) return 1;
	if ((getprop("/position/gear-agl-ft") or 0) >= 2 or running()) return 0;
	var apt = airportinfo();
	if (apt == nil) return 1;                    # out in a field, engine off: parked
	var rw = call(func apt.runways, [], nil, nil, var err = []);
	return (size(err) or rw == nil) ? 0 : on_runway(geo.aircraft_position(), rw) == nil;
};

var set_start_state = func {
	var ramp = ramp_start();
	var parked = ramp or parked_start();
	var tied = ramp or (parked and tiedown_spot() != nil);
	setprop(S ~ "ramp-start", ramp);
	setprop(S ~ "parked-start", parked);
	setprop(C ~ "chocks", parked);
	setprop(C ~ "tiedown-left", tied);
	setprop(C ~ "tiedown-right", tied);
	setprop(C ~ "tiedown-tail", tied);
	setprop(C ~ "yoke-belted", parked);
	setprop(C ~ "seat-belts", !parked);
	setprop(C ~ "seat-backs-erect", 1);
	setprop(C ~ "storm-window-open", 0);
	setprop(C ~ "door-latched", 1);
	setprop(C ~ "towbar-stowed", 1);
	setprop(C ~ "stall-vane-test", 0);
	foreach (var n; ["pitot-drained", "static-drained", "annun-tested", "stall-warning-checked",
			"controls-checked", "brakes-checked", "cockpit-lighting-checked", "transponder-checked"])
		setprop(S ~ n, !parked);
	foreach (var n; ["front-frost", "side-frost", "front-fog", "side-fog"])
		if (getprop(S ~ "glass/" ~ n) == nil) setprop(S ~ "glass/" ~ n, 0);
	setprop(S ~ "breakers-in", 1);
	setprop(S ~ "controls-travel", "0 of 6");
	update_hold();
	if (parked) place_ramp_items();
};

var update_hold = func {
	var h = getprop(C ~ "chocks") or getprop(C ~ "tiedown-left") or getprop(C ~ "tiedown-right")
		or getprop(C ~ "tiedown-tail");
	setprop(C ~ "wheel-hold", h ? 1 : 0);
	setprop(S ~ "tied-down", (getprop(C ~ "tiedown-left") or getprop(C ~ "tiedown-right")
		or getprop(C ~ "tiedown-tail")) ? 1 : 0);
};

# ------------------------------------------------------------------ walkaround and cabin actions
var outside_ok = func(what) {
	# You get out of the airplane to do these. Nobody walks to the wheels with the propeller turning.
	if (running()) { tip("Shut the engine down before you get out to " ~ what ~ "."); return 0; }
	if (!(getprop("/gear/gear[1]/wow") or 0)) { tip("That has to be done on the ground."); return 0; }
	return 1;
};

var toggle = func(name, on_txt, off_txt) {
	var v = !getprop(C ~ name);
	setprop(C ~ name, v);
	tip(v ? on_txt : off_txt);
	update_hold();
};

var chocks = func(put) {
	if (!outside_ok(put ? "put the chocks in" : "pull the chocks")) return;
	setprop(C ~ "chocks", put);
	update_hold(); draw_ramp_items();
	tip(put ? "Chocks in at both main wheels." : "Chocks pulled and stowed.");
};

# Tie-downs need the rings or anchors set in the ramp, so they only go on at a parking spot of the airport's
# ground network (at KEZM the ramp spots fgfs-mga --ramp uses). Chocks go on anywhere on the ground.
var TIEDOWN_SPOT_M = 15;    # a groundnet parking spot's radius is about 12 m
var nearest_spot = func(pos, spots) {
	var best = nil; var best_d = 1e9;
	foreach (var p; spots) {
		var d = pos.distance_to(geo.Coord.new().set_latlon(p.lat, p.lon));
		if (d < best_d) { best_d = d; best = p.name; }
	}
	return best_d <= TIEDOWN_SPOT_M ? best : nil;
};
var tiedown_spot = func {
	var apt = airportinfo();
	if (apt == nil) return nil;
	var spots = call(func apt.parking(), [], nil, nil, var err = []);
	if (size(err) or spots == nil) return nil;
	return nearest_spot(geo.aircraft_position(), spots);
};

var tiedown = func(which, put) {
	if (!outside_ok(put ? "tie the airplane down" : "untie the airplane")) return;
	if (put and tiedown_spot() == nil) {
		tip("No tie-down rings here: they are at the ramp's parking spots. Chock the wheels instead.");
		return;
	}
	if (which == "all") {
		foreach (var w; ["left", "right", "tail"]) setprop(C ~ "tiedown-" ~ w, put);
	} else setprop(C ~ "tiedown-" ~ which, put);
	update_hold(); draw_ramp_items();
	tip(put ? "Tied down." : "Untied (" ~ which ~ ").");
};

var yoke_belt = func(put) {
	setprop(C ~ "yoke-belted", put);
	tip(put ? "Control wheel secured with the seat belt." : "Seat belt off the control wheel.");
};

var drain = func(which) {
	if (!outside_ok("drain the " ~ which)) return;
	setprop(S ~ which ~ "-drained", 1);
	# Water collects in the pitot and static lines after rain or a humid night.
	var wet = (getprop("/environment/rain-norm") or 0) > 0.05 or (getprop(S ~ "rained-while-parked") or 0)
		or ((getprop("/environment/temperature-degc") or 20) - (getprop("/environment/dewpoint-degc") or 0) < 1.0);
	tip((which == "pitot" ? "Pitot drain" : "Static drain") ~ (wet ? ": a few drops of water, drained, valve closed."
		: ": dry, valve closed."));
};

var stall_vane = func {
	# Lift the detector on the left wing leading edge: the horn sounds if the master switch is on.
	if (!outside_ok("lift the stall warning vane")) return;
	setprop(C ~ "stall-vane-test", 1);
	if (bus() >= 8) {
		setprop(S ~ "stall-warning-checked", 1);
		tip("Vane up: stall horn sounds.");
	} else tip("Vane up: no horn. The master switch has to be ON for this check.");
	settimer(func setprop(C ~ "stall-vane-test", 0), 2.0);
};

var storm_window = func {
	toggle("storm-window-open", "Storm window open.", "Storm window closed and latched.");
};

var door_latch = func {
	if ((getprop("/fdm/jsbsim/extra/door-main-norm") or 0) > 0.02 and !getprop(C ~ "door-latched")) {
		tip("Close the door first, then latch it."); return;
	}
	toggle("door-latched", "Cabin door: top latch and handle secured.", "Cabin door unlatched.");
};

var door_closed_listener = func(n) {
	# Opening the door undoes the latch; closing it leaves it unlatched until you latch it.
	if ((n.getValue() or 0) > 0.5) setprop(C ~ "door-latched", 0);
};

# ------------------------------------------------------------------ ramp items, drawn
# Body frame of the FGAddon PA28 (metres, x aft, y right, z up; the VRP is the origin), from
# Systems/pa28-ground-reactions.xml: main wheels x -0.706, y +-1.514, ground at z -1.257.
# Tie-down rings: under each wing outboard of the gear and on the tail skid (TAIL_1, x 3.24).
# The wing ring station is an estimate from photos of PA-28s, not a drawing.
var MAIN_X = -0.706; var MAIN_Y = 1.514;
var RING_WING_X = -0.85; var RING_WING_Y = 3.40; var RING_TAIL_X = 3.10;
var models = {};
var model_dir = func { return "Aircraft/PA28/Models/mga-ramp/"; };

var body_to_geo = func(x, y) {
	var hdg = getprop("/orientation/heading-deg");
	var c = geo.aircraft_position();
	# forward = -x, right = +y
	var fwd = -x; var rt = y;
	var dist = math.sqrt(fwd * fwd + rt * rt);
	if (dist > 0.01) c.apply_course_distance(hdg + math.atan2(rt, fwd) * R2D, dist);
	var e = geo.elevation(c.lat(), c.lon());
	if (e != nil) c.set_alt(e);
	return c;
};

var put = func(key, file, x, y) {
	if (contains(models, key) and models[key] != nil) return;
	var c = body_to_geo(x, y);
	models[key] = geo.put_model(model_dir() ~ file, c, getprop("/orientation/heading-deg"));
};

var take = func(key) {
	if (contains(models, key) and models[key] != nil) { models[key].remove(); models[key] = nil; }
};

var draw_ramp_items = func {
	if (getprop(C ~ "chocks")) {
		put("chock-l", "chocks.xml", MAIN_X, -MAIN_Y);
		put("chock-r", "chocks.xml", MAIN_X, MAIN_Y);
	} else { take("chock-l"); take("chock-r"); }
	if (getprop(C ~ "tiedown-left")) put("tie-l", "tiedown-wing.xml", RING_WING_X, -RING_WING_Y); else take("tie-l");
	if (getprop(C ~ "tiedown-right")) put("tie-r", "tiedown-wing.xml", RING_WING_X, RING_WING_Y); else take("tie-r");
	if (getprop(C ~ "tiedown-tail")) put("tie-t", "tiedown-tail.xml", RING_TAIL_X, 0); else take("tie-t");
};

var place_ramp_items = func {
	# The aircraft settles on its gear in the first seconds; draw once it has.
	settimer(draw_ramp_items, 3.0);
};

# ------------------------------------------------------------------ glass: frost outside, fog inside
# One temperature for the windshield and one for the side windows, each pulled toward the outside
# air (faster with airspeed) and toward the cabin air (faster on the windshield with the defroster
# on). Parked under a clear night sky the glass sits a few degrees below the air, which is how
# frost forms on a 2 C morning. Frost grows where the glass is below the frost point and below 0 C;
# fog grows where the inside face is below the cabin's dew point (air plus the people breathing).
var G = { front: nil, side: nil, cabin: nil, front_frost: 0, side_frost: 0, front_fog: 0, side_fog: 0 };

var sun_elev = func {
	var e = getprop("/sim/time/sun-angle-rad");   # angle from the zenith
	return e == nil ? 30 : 90 - e * R2D;
};

var COVER = {"clear": 0, "few": 0.2, "scattered": 0.45, "broken": 0.75, "overcast": 1};
var cloud_cover = func {
	var best = 0;
	foreach (var l; props.globals.getNode("/environment/clouds", 1).getChildren("layer")) {
		var c = l.getValue("coverage") or "clear";
		var v = contains(COVER, c) ? COVER[c] : 0;
		if (v > best) best = v;
	}
	return best;
};

var sky_cooling = func {
	# Radiation to a clear sky cools a parked airplane's skin below the air; wind and cloud stop it.
	var kt = getprop("/velocities/groundspeed-kt") or 0;
	if (kt > 5) return 0;
	var wind = getprop("/environment/wind-speed-kt") or 0;
	var calm = math.max(0, 1 - wind / 12);
	var night = math.max(0, math.min(1, 1 - sun_elev() / 20));
	return 3.0 * (1 - cloud_cover()) * calm * night;
};

var heater_air = func(oat) {
	# Exhaust-muff heat, only with the engine running; hotter with more power.
	if (!running()) return oat;
	var rpm = getprop("/engines/engine[0]/rpm") or 0;
	return oat + 15 + 30 * math.min(1, rpm / 2400);
};

var glass_step = func(dt) {
	var oat = getprop("/environment/temperature-degc");
	var dew = getprop("/environment/dewpoint-degc");
	if (oat == nil or dew == nil) return;
	# FlightGear eases a new METAR's temperature in over several minutes; on the ground the station's own
	# reading is the air around the airplane.
	var mt = getprop("/environment/metar/temperature-degc"); var md = getprop("/environment/metar/dewpoint-degc");
	if (mt != nil and md != nil and (getprop("/position/altitude-agl-ft") or 0) < 50 and math.abs(mt) < 60) {
		oat = mt; dew = md;
	}
	# give the weather (live METAR on the board) time to arrive before the glass is set from it
	if (G.cabin == nil and (getprop("/sim/time/elapsed-sec") or 0) < 25) return;
	var ias = math.max(0, getprop("/velocities/airspeed-kt") or 0);
	var heat = getprop("/controls/switches/cabin-heat-lag") or 0;
	var defrost = (getprop("/controls/switches/defroster-lag") or 0) * heat;  # the defroster takes heater air
	var outside = oat - sky_cooling();
	var people = 1 + (getprop("/sim/mga-cockpit/passengers") or 0);
	var sun = math.max(0, math.sin(math.max(0, sun_elev()) * D2R)) * (1 - cloud_cover());
	if (G.cabin == nil) {
		G.cabin = oat + 4 * sun; G.front = outside; G.side = outside;
		# a parked airplane has had all night: frost already on the glass if it was below the frost point
		var f0 = (outside < 0 and outside < dew) ? math.min(0.85, (dew - outside) / 2.5) : 0;
		G.front_frost = G.side_frost = f0;
	}
	# cabin air: toward outside (leaks, storm window), sun on the glass, heater
	var leak = 1 / 900 + (getprop(C ~ "storm-window-open") ? 1 / 120 : 0) + ias / 60000;
	G.cabin += dt * ((oat + 6 * sun - G.cabin) * leak + heat * (heater_air(oat) - G.cabin) / 150);
	var k_out = 1 / 600 + math.sqrt(ias) / 400;
	var k_in = 1 / 900;
	G.front += dt * (k_out * (outside - G.front) + (k_in + defrost / 150) * (G.cabin - G.front) + sun * 0.002);
	G.side += dt * (k_out * (outside - G.side) + k_in * (G.cabin - G.side) + sun * 0.002);
	G.front = math.max(-60, math.min(80, G.front)); G.side = math.max(-60, math.min(80, G.side));
	var cabin_dew = dew + 0.6 * people;            # breath adds moisture
	foreach (var w; ["front", "side"]) {
		var t = G[w];
		var f = G[w ~ "_frost"];
		if (t < 0 and t < dew) f += dt * (dew - t) / 1500;        # deposition
		else if (t >= 0) f -= dt * (0.02 + t / 400);              # melts
		else f -= dt / 3000;                                      # sublimates slowly
		# a warm inside face (defroster) melts outside frost through the glass
		G[w ~ "_frost"] = math.max(0, math.min(1, f));
		# inside face sits between the glass and the cabin air
		var inside = t + 0.3 * (G.cabin - t);
		var g = G[w ~ "_fog"];
		if (inside < cabin_dew) g += dt * (cabin_dew - inside) / 400;
		else g -= dt * (0.004 + (inside - cabin_dew) / 300);
		G[w ~ "_fog"] = math.max(0, math.min(1, g));
	}
	setprop(S ~ "glass/front-degc", G.front);
	setprop(S ~ "glass/side-degc", G.side);
	setprop(S ~ "glass/cabin-degc", G.cabin);
	setprop(S ~ "glass/front-frost", G.front_frost);
	setprop(S ~ "glass/side-frost", G.side_frost);
	setprop(S ~ "glass/front-fog", G.front_fog);
	setprop(S ~ "glass/side-fog", G.side_fog);
	if ((getprop("/environment/rain-norm") or 0) > 0.05 and (getprop("/velocities/groundspeed-kt") or 0) < 3)
		setprop(S ~ "rained-while-parked", 1);
};

var scrape = func {
	if (!outside_ok("scrape the frost off")) return;
	G.front_frost = 0; G.side_frost = 0;
	tip("Windshield and windows scraped clear.");
};

# ------------------------------------------------------------------ checks that remember
var travel = { ail_lo: 0, ail_hi: 0, ele_lo: 0, ele_hi: 0, rud_lo: 0, rud_hi: 0 };

var checks_step = func {
	if (getprop("/controls/switches/annun-test") and bus() >= 8) setprop(S ~ "annun-tested", 1);
	if ((getprop("/controls/switches/panel-lights-factor") or 0) > 0.1 and bus() >= 8)
		setprop(S ~ "cockpit-lighting-checked", 1);
	var a = getprop("/controls/flight/aileron") or 0;
	var e = getprop("/controls/flight/elevator") or 0;
	var r = getprop("/controls/flight/rudder") or 0;
	if (!getprop(C ~ "yoke-belted")) {
		travel.ail_lo = travel.ail_lo or a < -0.9; travel.ail_hi = travel.ail_hi or a > 0.9;
		travel.ele_lo = travel.ele_lo or e < -0.9; travel.ele_hi = travel.ele_hi or e > 0.9;
	}
	travel.rud_lo = travel.rud_lo or r < -0.9; travel.rud_hi = travel.rud_hi or r > 0.9;
	if (travel.ail_lo and travel.ail_hi and travel.ele_lo and travel.ele_hi and travel.rud_lo and travel.rud_hi)
		setprop(S ~ "controls-checked", 1);
	setprop(S ~ "controls-travel", (travel.ail_lo + travel.ail_hi + travel.ele_lo + travel.ele_hi
		+ travel.rud_lo + travel.rud_hi) ~ " of 6");
	var gs = getprop("/velocities/groundspeed-kt") or 0;
	var br = math.max(getprop("/controls/gear/brake-left") or 0, getprop("/controls/gear/brake-right") or 0);
	if (gs > 2 and br > 0.5 and !getprop(C ~ "wheel-hold")) setprop(S ~ "brakes-checked", 1);
	var xpdr = getprop("/instrumentation/transponder/inputs/knob-mode");
	if (xpdr != nil and xpdr >= 4) setprop(S ~ "transponder-checked", 1);   # 4 = ON, 5 = ALT
	var cbs = props.globals.getNode("/controls/electrical/circuit-breakers", 1).getChildren();
	var allin = 1;
	foreach (var cb; cbs) if (cb.getBoolValue()) allin = 0;
	setprop(S ~ "breakers-in", allin);
	# a door left unlatched pops ajar once the slipstream pulls on it (a well-known PA-28 habit)
	if (!getprop(C ~ "door-latched") and (getprop("/fdm/jsbsim/extra/door-main-cmd") or 0) < 0.5
			and (getprop("/velocities/airspeed-kt") or 0) > 65 and rand() < 0.01) {
		setprop("/fdm/jsbsim/extra/door-main-cmd", 0.06);
		tip("The cabin door has popped ajar: the top latch wasn't secured.");
	}
	var hold = getprop(C ~ "wheel-hold");
	if (hold and (getprop("/engines/engine[0]/rpm") or 0) > 1500 and !getprop(S ~ "hold-warned")) {
		setprop(S ~ "hold-warned", 1);
		tip(getprop(S ~ "tied-down") ? "The airplane is still tied down." : "The chocks are still in.");
	}
	if (!hold) setprop(S ~ "hold-warned", 0);
};

# ------------------------------------------------------------------ landing gear that breaks
var J = "/fdm/jsbsim/";
var LEGS = [["nose", 0, "nose gear"], ["left", 1, "left main gear"], ["right", 2, "right main gear"]];
var gear_broken = func(leg) {
	var name = leg[0]; var unit = leg[1];
	if (!getprop(J ~ "crash-stress/mga-" ~ name ~ "-gear-broken")) return;
	var fpm = (getprop(J ~ "crash-stress/mga-" ~ name ~ "-gear-hit-fps") or 0) * 60;
	var limit = (getprop(J ~ "crash-stress/mga-gear-limit-fps") or 0) * 60 / 1.5;
	setprop(J ~ "gear/unit[" ~ unit ~ "]/pos-norm", 0);
	if (name == "nose") {
		# the stock nose damage: the nose and the engine contact points go, and the engine stops (prop strike)
		setprop(J ~ "crash-stress/nose-damaged", 1);
		setprop(J ~ "contact/unit[9]/pos-norm", 0);
	}
	if (contains(libraries, "damagedHappened")) libraries.damagedHappened = 1;   # so Repair Aircraft restores it
	var txt = sprintf("Your %s broke: it hit at %d fpm (certified for %d fpm).", leg[2], fpm, limit);
	if (name == "nose") txt ~= " The propeller struck the ground.";
	screen.log.write(txt, 1, 0.3, 0.3);
	print("mga-cockpit: " ~ txt);
};
var gear_repaired = func {
	# the stock repair lifts the plane about 5 ft and drops it back on its wheels: hold the gear safe meanwhile
	setprop(J ~ "crash-stress/mga-gear-armed", 0);
	settimer(func setprop(J ~ "crash-stress/mga-gear-armed", 1), 4.0);
	foreach (var leg; LEGS) {
		setprop(J ~ "crash-stress/mga-" ~ leg[0] ~ "-gear-broken", 0);
		setprop(J ~ "crash-stress/mga-" ~ leg[0] ~ "-gear-hit-fps", 0);
	}
};
var gear_hooked = 0;
var hook_gear = func {
	if (gear_hooked) return;
	gear_hooked = 1;
	foreach (var leg; LEGS) {
		(func(l) { setlistener(J ~ "crash-stress/mga-" ~ l[0] ~ "-gear-broken", func gear_broken(l), 0, 0); })(leg);
	}
	# PA28 > Repair Aircraft (and the start of every flight) run the stock crashStress.reset: clear ours first,
	# so the restored legs don't break again at once
	if (contains(libraries, "crashStress") and typeof(libraries.crashStress.reset) == "func") {
		var stock_reset = libraries.crashStress.reset;
		libraries.crashStress.reset = func { gear_repaired(); stock_reset(); };
	}
};

# ------------------------------------------------------------------ dialog
var dialog = func { fgcommand("dialog-show", props.Node.new({"dialog-name": "mga-walkaround"})); };

# ------------------------------------------------------------------ start
var glass_timer = nil; var checks_timer = nil;
var started = 0;
setlistener("/sim/signals/fdm-initialized", func {
	set_start_state();
	G.cabin = nil;
	panel_fill_step();
	if (!started) {
		started = 1;
		gui.Dialog.new("/sim/gui/dialogs/mga-walkaround/dialog",
			getprop("/sim/aircraft-dir") ~ "/gui/dialogs/mga-walkaround.xml");
		glass_timer = maketimer(1.0, func {
			if (!getprop("/sim/freeze/clock")) glass_step(1.0 * (getprop("/sim/speed-up") or 1));
			panel_fill_step();
			cabin_lights();
		});
		glass_timer.start();
		checks_timer = maketimer(0.25, checks_step);
		checks_timer.start();
		setlistener("/fdm/jsbsim/extra/door-main-cmd", door_closed_listener, 0, 0);
		hook_gear();
		foreach (var d; [["maplight", 0], ["maplight-dim", 0.5], ["elwire", 0], ["elwire-dim", 0.7], ["elwire-color", "red"],
				["underglow", 0], ["underglow-color", "nav"]])
			if (getprop("/controls/mga/" ~ d[0]) == nil) setprop("/controls/mga/" ~ d[0], d[1]);
		foreach (var p; ["maplight", "maplight-dim", "elwire", "elwire-dim", "elwire-color", "underglow", "underglow-color"])
			setlistener("/controls/mga/" ~ p, cabin_lights, 0, 0);
		setlistener("/controls/lighting/nav-lights", cabin_lights, 0, 0);
	}
	cabin_lights();
});
setlistener("/sim/signals/reinit", func(n) { if (!n.getValue()) { foreach (var k; keys(models)) take(k); } });
