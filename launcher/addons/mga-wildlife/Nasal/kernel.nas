# mga-wildlife kernel: bounded ambient flock steering (fgfs-mga, GPL-2.0-or-later), 2026-12-17.
# A line-for-line port of aircraft/wildlife/ambient.py (flock_acceleration, step_agent,
# advance_population). Pure Nasal: no property tree, so nasal-run can test it outside FlightGear.
# tests/test_kernel_parity.py runs both on the same scenario and requires the same numbers.
# Frame: local metres, x east, y north, z up. Velocities are ground-relative; wind is the air's
# ground velocity. Alignment works in air-relative velocity, as ambient.py does.
# This is a steering/kinematics layer, not a flapping-wing force model (see ambient.py's header).

var v_add = func(a, b) { [a[0] + b[0], a[1] + b[1], a[2] + b[2]] };
var v_sub = func(a, b) { [a[0] - b[0], a[1] - b[1], a[2] - b[2]] };
var v_scale = func(a, s) { [a[0] * s, a[1] * s, a[2] * s] };
var v_dot = func(a, b) { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] };
var v_cross = func(a, b) {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
};
var v_norm = func(a) { math.sqrt(v_dot(a, a)) };
var v_unit = func(a) {
    var m = v_norm(a);
    if (m <= 1e-12) return [0, 0, 0];
    return v_scale(a, 1.0 / m);
};
var v_clamp = func(a, maximum) {
    var m = v_norm(a);
    if (m <= maximum or m <= 1e-12) return a;
    return v_scale(a, maximum / m);
};
var _min = func(a, b) { a < b ? a : b };
var _max = func(a, b) { a > b ? a : b };

# Species flight-envelope values (ambient.py SpeciesMotionLimits). Callers supply them.
var Limits = func(max_airspeed_mps, max_acceleration_mps2, max_turn_rate_deg_s, cruise_power_w_per_kg) {
    return { max_airspeed_mps: max_airspeed_mps, max_acceleration_mps2: max_acceleration_mps2,
             max_turn_rate_deg_s: max_turn_rate_deg_s, cruise_power_w_per_kg: cruise_power_w_per_kg };
};
# ambient.py FlockConfig defaults.
var FlockConfig = func(neighbor_radius_m = 18.0, separation_radius_m = 3.0, separation_weight = 1.6,
                       alignment_weight = 0.8, cohesion_weight = 0.45) {
    if (separation_radius_m > neighbor_radius_m) die("separation_radius_m cannot exceed neighbor_radius_m");
    return { neighbor_radius_m: neighbor_radius_m, separation_radius_m: separation_radius_m,
             separation_weight: separation_weight, alignment_weight: alignment_weight,
             cohesion_weight: cohesion_weight };
};
# ambient.py AmbientAgent, as a mutable hash (Nasal has no frozen dataclass; step returns a new one).
var Agent = func(id, species, pos, vel, mass_kg, energy_j) {
    var a = { id: id, species: species, pos: pos, vel: vel, mass_kg: mass_kg, energy_j: energy_j,
              active: 1, energy_state: "powered" };
    if (energy_j <= 0) { a.energy_state = "depleted"; a.active = 0; a.vel = [0, 0, 0]; }
    return a;
};
var copy_agent = func(a) {
    return { id: a.id, species: a.species, pos: a.pos, vel: a.vel, mass_kg: a.mass_kg,
             energy_j: a.energy_j, active: a.active, energy_state: a.energy_state };
};

# String compare for the deterministic id order ambient.py uses (sorted by agent_id).
var id_cmp = func(a, b) { cmp(a.id, b.id) };

var flock_acceleration = func(agent, neighbors, wind, limits, config) {
    var radius_sq = config.neighbor_radius_m * config.neighbor_radius_m;
    var candidates = [];
    foreach (var other; neighbors) {
        if (!other.active or other.id == agent.id or other.species != agent.species) continue;
        var offset = v_sub(other.pos, agent.pos);
        if (v_dot(offset, offset) <= radius_sq) append(candidates, other);
    }
    if (!size(candidates)) return [0, 0, 0];

    var separation = [0, 0, 0];
    var alignment_sum = [0, 0, 0];
    var position_sum = [0, 0, 0];
    var aligned_count = 0;
    var separated_count = 0;
    foreach (var other; sort(candidates, id_cmp)) {
        var offset = v_sub(agent.pos, other.pos);
        var distance = v_norm(offset);
        if (distance <= 1e-9) {
            var sign = cmp(agent.id, other.id) > 0 ? 1.0 : -1.0;
            separation = v_add(separation, [sign, 0, 0]);
        } elsif (distance < config.separation_radius_m) {
            var away = v_scale(offset, 1.0 / distance);
            var strength = (config.separation_radius_m - distance) / config.separation_radius_m;
            separation = v_add(separation, v_scale(away, strength / _max(distance, 0.25)));
            separated_count += 1;
        }
        alignment_sum = v_add(alignment_sum, v_sub(other.vel, wind));
        position_sum = v_add(position_sum, other.pos);
        aligned_count += 1;
    }
    var alignment = [0, 0, 0];
    var cohesion = [0, 0, 0];
    if (aligned_count) {
        var mean_air = v_scale(alignment_sum, 1.0 / aligned_count);
        alignment = v_sub(mean_air, v_sub(agent.vel, wind));
        cohesion = v_sub(v_scale(position_sum, 1.0 / aligned_count), agent.pos);
    }
    if (separated_count) separation = v_scale(separation, 1.0 / separated_count);
    cohesion = v_unit(cohesion);
    separation = v_unit(separation);
    alignment = v_clamp(alignment, limits.max_airspeed_mps);

    var A = limits.max_acceleration_mps2;
    var vmax = _max(limits.max_airspeed_mps, 1e-9);
    var req = [0, 0, 0];
    for (var k = 0; k < 3; k += 1)
        req[k] = config.separation_weight * A * separation[k]
               + config.alignment_weight * A * alignment[k] / vmax
               + config.cohesion_weight * A * cohesion[k];
    return v_clamp(req, A);
};

var rotate_toward = func(current, target, max_angle_rad) {
    var cs = v_norm(current);
    var ts = v_norm(target);
    if (ts <= 1e-12) return [0, 0, 0];
    if (cs <= 1e-12) return target;
    var a = v_unit(current);
    var b = v_unit(target);
    var cosine = _max(-1.0, _min(1.0, v_dot(a, b)));
    var angle = math.acos(cosine);
    if (angle <= max_angle_rad or angle <= 1e-12) return target;
    var axis = v_unit(v_cross(a, b));
    if (v_norm(axis) <= 1e-12) {
        axis = v_unit(v_cross(a, [0, 0, 1]));
        if (v_norm(axis) <= 1e-12) axis = [0, 1, 0];
    }
    var c = math.cos(max_angle_rad);
    var s = math.sin(max_angle_rad);
    var rotated = v_add(v_add(v_scale(a, c), v_scale(v_cross(axis, a), s)),
                        v_scale(axis, v_dot(axis, a) * (1.0 - c)));
    return v_scale(rotated, ts);
};

# ambient.py step_agent. extra_accel is the caller's goal steering (height band, wander, escape);
# it is added to the flock request and the sum is held to the species' acceleration limit.
# With extra_accel nil the result is exactly ambient.py's.
var step_agent = func(agent, neighbors, dt, wind, limits, config, extra_accel = nil) {
    if (dt <= 0) die("dt_seconds must be finite and greater than zero");
    if (dt > 0.25) die("dt_seconds must not exceed 0.25 s; substep large frames");
    if (!agent.active) return agent;
    var out = copy_agent(agent);
    if (agent.energy_j <= 0 or agent.energy_state == "depleted") {
        out.active = 0; out.energy_state = "depleted"; out.vel = [0, 0, 0];
        return out;
    }
    var req = flock_acceleration(agent, neighbors, wind, limits, config);
    if (extra_accel != nil) req = v_clamp(v_add(req, extra_accel), limits.max_acceleration_mps2);
    var current_air = v_sub(agent.vel, wind);
    var proposed_air = v_clamp(v_add(current_air, v_scale(req, dt)), limits.max_airspeed_mps);
    var max_turn = limits.max_turn_rate_deg_s * math.pi / 180.0 * dt;
    var new_air = rotate_toward(current_air, proposed_air, max_turn);
    var new_ground = v_add(new_air, wind);
    out.pos = v_add(agent.pos, v_scale(new_ground, dt));   # position integrates velocity; no snapping
    var new_energy = _max(0.0, agent.energy_j - limits.cruise_power_w_per_kg * agent.mass_kg * dt);
    out.energy_j = new_energy;
    if (new_energy <= 0) { out.vel = [0, 0, 0]; out.active = 0; out.energy_state = "depleted"; }
    else out.vel = new_ground;
    return out;
};

# Spatial hash (ambient.py SpatialHash) with the same work ceilings (PopulationBudget defaults).
var Budget = func(max_agents = 512, max_grid_cells = 512, max_cells_per_query = 27,
                  max_candidate_visits_per_query = 96) {
    return { max_agents: max_agents, max_grid_cells: max_grid_cells,
             max_cells_per_query: max_cells_per_query,
             max_candidate_visits_per_query: max_candidate_visits_per_query };
};
var _key = func(p, size) {
    return math.floor(p[0] / size) ~ "," ~ math.floor(p[1] / size) ~ "," ~ math.floor(p[2] / size);
};
var Grid = func(cell, agents) {
    var cells = {};
    var n = 0;
    foreach (var a; agents) {
        if (!a.active) continue;
        var k = _key(a.pos, cell);
        if (!contains(cells, k)) { cells[k] = []; n += 1; }
        append(cells[k], a);
    }
    return { cell: cell, cells: cells, count: n };
};
# Returns nil when a query would exceed its budget (ambient.py raises PopulationBudgetExceeded;
# the caller here fails the frame closed the same way: no agent moves that frame).
var grid_query = func(g, p, radius, budget) {
    var lo = [math.floor((p[0] - radius) / g.cell), math.floor((p[1] - radius) / g.cell), math.floor((p[2] - radius) / g.cell)];
    var hi = [math.floor((p[0] + radius) / g.cell), math.floor((p[1] + radius) / g.cell), math.floor((p[2] + radius) / g.cell)];
    var ncell = (hi[0] - lo[0] + 1) * (hi[1] - lo[1] + 1) * (hi[2] - lo[2] + 1);
    if (ncell > budget.max_cells_per_query) return nil;
    var r2 = radius * radius;
    var found = [];
    var visits = 0;
    for (var ix = lo[0]; ix <= hi[0]; ix += 1)
        for (var iy = lo[1]; iy <= hi[1]; iy += 1)
            for (var iz = lo[2]; iz <= hi[2]; iz += 1) {
                var k = ix ~ "," ~ iy ~ "," ~ iz;
                if (!contains(g.cells, k)) continue;
                foreach (var a; g.cells[k]) {
                    visits += 1;
                    if (visits > budget.max_candidate_visits_per_query) return nil;
                    var d = v_sub(a.pos, p);
                    if (v_dot(d, d) <= r2) append(found, a);
                }
            }
    return found;
};

# ambient.py advance_population. agents: vector of Agent hashes. limits/configs: hashes by species.
# extra: optional func(agent) returning an extra acceleration (or nil).
# Returns the new vector, or nil if a work budget was exceeded (frame failed closed).
var advance_population = func(agents, dt, wind, limits_by_species, config_by_species, budget, extra = nil) {
    if (dt <= 0 or dt > 0.25) die("dt_seconds must be in (0, 0.25]");
    if (size(agents) > budget.max_agents) return nil;
    var radius = 1.0;
    var any = 0;
    foreach (var a; agents) {
        if (!a.active) continue;
        if (!contains(limits_by_species, a.species)) die("missing species motion limits: " ~ a.species);
        var r = contains(config_by_species, a.species) ? config_by_species[a.species].neighbor_radius_m : 18.0;
        radius = any ? _max(radius, r) : r;
        any = 1;
    }
    var g = Grid(radius, agents);
    if (g.count > budget.max_grid_cells) return nil;
    var out = [];
    foreach (var a; agents) {
        if (!a.active) { append(out, a); continue; }
        var cfg = contains(config_by_species, a.species) ? config_by_species[a.species] : FlockConfig();
        var nb = grid_query(g, a.pos, cfg.neighbor_radius_m, budget);
        if (nb == nil) return nil;
        append(out, step_agent(a, nb, dt, wind, limits_by_species[a.species], cfg,
                               extra == nil ? nil : extra(a)));
    }
    return out;
};

# Swept-sphere first contact during a step (aircraft/wildlife/impact.py swept_sphere_contact).
# Returns the contact time in [0, step] or nil. Relative linear motion; rotation is out of scope.
var swept_contact_time = func(pa, pb, va, vb, ra, rb, step) {
    var p = v_sub(pb, pa);
    var v = v_sub(vb, va);
    var r = ra + rb;
    var c = v_dot(p, p) - r * r;
    if (c <= 0) return 0.0;                      # already touching at the start
    var a = v_dot(v, v);
    if (a <= 1e-18) return nil;
    var b = 2.0 * v_dot(p, v);
    if (b >= 0) return nil;                      # not approaching
    var disc = b * b - 4.0 * a * c;
    if (disc < 0) return nil;
    var t = (-b - math.sqrt(disc)) / (2.0 * a);
    if (t < 0 or t > step) return nil;
    return t;
};
