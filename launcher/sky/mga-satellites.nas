# mga-satellites.nas (fgfs-mga sky): real satellites in FlightGear's night sky, from public orbital
# elements (CelesTrak TLEs, fetched by fgfs-mga at launch, launcher/sky/satellites.py).
#
# Each satellite is propagated with SGP4 (near-Earth, WGS-72, the model the elements are made for; a port
# of Vallado et al. 2006, "Revisiting Spacetrack Report #3", checked against the reference sgp4 package in
# launcher/sky/tests). TEME is turned to Earth-fixed by Greenwich mean sidereal time (polar motion, a few
# metres, left out). A satellite is drawn only when it really would be seen:
#  - above the horizon as seen from the eye (the Earth not in the way, so from altitude below 0 deg too),
#  - in sunlight (not in the Earth's cylindrical shadow),
#  - brighter than the faintest star FlightGear draws for this sky (the same twilight model as SimGear's
#    stars.cxx: no satellites in daylight, more as the sky darkens).
# Brightness: m = std + 5 log10(range/1000 km) - 2.5 log10(sin p + (pi - p) cos p)  (p = phase angle,
# a diffusely reflecting sphere; Matson/Molczan convention), plus atmospheric extinction
# 0.25 mag per airmass (Kasten-Young airmass, scaled by the pressure above the eye).
# Drawn as a point (about 2 pixels, brighter = whiter) on the line of sight, without fog, at 40% of the
# visibility (FlightGear leaves out models much past it), 1 to 30 km out.
# GPL-2.0-or-later.
#
# Inputs:  /environment/mga-satellites/file          the element file from satellites.py
#          /environment/mga-satellites/enabled       false hides them (default true)
#          /environment/mga-satellites/max-shown     points drawn at once (default and most 24)
#          /environment/mga-satellites/size-px       point size in pixels (default 2, like the fgfs-mga stars)
#          /environment/mga-satellites/announce      true: a tip at start (how many loaded) and one for each
#                                                    satellite that comes into view, with where to look (the
#                                                    Board window's night-sky check sets it; default false)
# Output:  /environment/mga-satellites/visible[n]/{name,norad,mag,az-deg,el-deg,range-km}  (1 Hz)
#          /environment/mga-satellites/status

var D2R_ = math.pi / 180;
var TWOPI = 2 * math.pi;
var X2O3 = 2.0 / 3.0;
# WGS-72 (SGP4's own constants)
var RE = 6378.135;
var MU = 398600.8;
var XKE = 60.0 / math.sqrt(RE * RE * RE / MU);
var J2 = 0.001082616;
var J3 = -0.00000253881;
var J4 = -0.00000165597;
var J3OJ2 = J3 / J2;

var fmodp = func(a, b) { return a - b * math.floor(a / b); }   # floored, like Python's %

# ---- SGP4 (near-Earth) ---------------------------------------------------------------------------------
# r: {epoch (JD), bstar, ecc, argp, incl, ma, raan (rad), n (rad/min, Kozai)}. Returns the state or nil
# (deep-space orbit, period >= 225 min, which needs SDP4).
var sgp4_init = func(r) {
  var ecco = r.ecc;
  var inclo = r.incl;
  var eccsq = ecco * ecco;
  var omeosq = 1.0 - eccsq;
  var rteosq = math.sqrt(omeosq);
  var cosio = math.cos(inclo);
  var cosio2 = cosio * cosio;
  var ak = math.pow(XKE / r.n, X2O3);
  var d1 = 0.75 * J2 * (3.0 * cosio2 - 1.0) / (rteosq * omeosq);
  var del = d1 / (ak * ak);
  var adel = ak * (1.0 - del * del - del * (1.0 / 3.0 + 134.0 * del * del / 81.0));
  del = d1 / (adel * adel);
  var no = r.n / (1.0 + del);
  if (TWOPI / no >= 225.0) return nil;
  var ao = math.pow(XKE / no, X2O3);
  var sinio = math.sin(inclo);
  var po = ao * omeosq;
  var con42 = 1.0 - 5.0 * cosio2;
  var s = { epoch: r.epoch, bstar: r.bstar, ecco: ecco, inclo: inclo, argpo: r.argp, mo: r.ma,
            nodeo: r.raan, no_unkozai: no, con41: -con42 - cosio2 - cosio2,
            d2: 0, d3: 0, d4: 0, t3cof: 0, t4cof: 0, t5cof: 0 };
  var posq = po * po;
  var rp = ao * (1.0 - ecco);
  var ss = 78.0 / RE + 1.0;
  var q = (120.0 - 78.0) / RE;
  var qzms2t = q * q * q * q;
  s.isimp = 0;
  if (rp < 220.0 / RE + 1.0) s.isimp = 1;
  var sfour = ss;
  var qzms24 = qzms2t;
  var perige = (rp - 1.0) * RE;
  if (perige < 156.0) {
    sfour = perige - 78.0;
    if (perige < 98.0) sfour = 20.0;
    var qt = (120.0 - sfour) / RE;
    qzms24 = qt * qt * qt * qt;
    sfour = sfour / RE + 1.0;
  }
  var pinvsq = 1.0 / posq;
  var tsi = 1.0 / (ao - sfour);
  s.eta = ao * ecco * tsi;
  var etasq = s.eta * s.eta;
  var eeta = ecco * s.eta;
  var psisq = math.abs(1.0 - etasq);
  var coef = qzms24 * math.pow(tsi, 4.0);
  var coef1 = coef / math.pow(psisq, 3.5);
  var cc2 = coef1 * no * (ao * (1.0 + 1.5 * etasq + eeta * (4.0 + etasq)) + 0.375 * J2 * tsi / psisq
            * s.con41 * (8.0 + 3.0 * etasq * (8.0 + etasq)));
  s.cc1 = r.bstar * cc2;
  var cc3 = 0.0;
  if (ecco > 1.0e-4) cc3 = -2.0 * coef * tsi * J3OJ2 * no * sinio / ecco;
  s.x1mth2 = 1.0 - cosio2;
  s.cc4 = 2.0 * no * coef1 * ao * omeosq * (s.eta * (2.0 + 0.5 * etasq) + ecco * (0.5 + 2.0 * etasq)
          - J2 * tsi / (ao * psisq) * (-3.0 * s.con41 * (1.0 - 2.0 * eeta + etasq * (1.5 - 0.5 * eeta))
          + 0.75 * s.x1mth2 * (2.0 * etasq - eeta * (1.0 + etasq)) * math.cos(2.0 * r.argp)));
  s.cc5 = 2.0 * coef1 * ao * omeosq * (1.0 + 2.75 * (etasq + eeta) + eeta * etasq);
  var cosio4 = cosio2 * cosio2;
  var temp1 = 1.5 * J2 * pinvsq * no;
  var temp2 = 0.5 * temp1 * J2 * pinvsq;
  var temp3 = -0.46875 * J4 * pinvsq * pinvsq * no;
  s.mdot = no + 0.5 * temp1 * rteosq * s.con41 + 0.0625 * temp2 * rteosq * (13.0 - 78.0 * cosio2 + 137.0 * cosio4);
  s.argpdot = -0.5 * temp1 * con42 + 0.0625 * temp2 * (7.0 - 114.0 * cosio2 + 395.0 * cosio4)
              + temp3 * (3.0 - 36.0 * cosio2 + 49.0 * cosio4);
  var xhdot1 = -temp1 * cosio;
  s.nodedot = xhdot1 + (0.5 * temp2 * (4.0 - 19.0 * cosio2) + 2.0 * temp3 * (3.0 - 7.0 * cosio2)) * cosio;
  s.omgcof = r.bstar * cc3 * math.cos(r.argp);
  s.xmcof = 0.0;
  if (ecco > 1.0e-4) s.xmcof = -X2O3 * coef * r.bstar / eeta;
  s.nodecf = 3.5 * omeosq * xhdot1 * s.cc1;
  s.t2cof = 1.5 * s.cc1;
  var den = 1.0 + cosio;
  if (math.abs(den) <= 1.5e-12) den = 1.5e-12;
  s.xlcof = -0.25 * J3OJ2 * sinio * (3.0 + 5.0 * cosio) / den;
  s.aycof = -0.5 * J3OJ2 * sinio;
  var dmt = 1.0 + s.eta * math.cos(r.ma);
  s.delmo = dmt * dmt * dmt;
  s.sinmao = math.sin(r.ma);
  s.x7thm1 = 7.0 * cosio2 - 1.0;
  if (s.isimp != 1) {
    var cc1sq = s.cc1 * s.cc1;
    s.d2 = 4.0 * ao * tsi * cc1sq;
    var temp = s.d2 * tsi * s.cc1 / 3.0;
    s.d3 = (17.0 * ao + sfour) * temp;
    s.d4 = 0.5 * temp * ao * tsi * (221.0 * ao + 31.0 * sfour) * s.cc1;
    s.t3cof = s.d2 + 2.0 * cc1sq;
    s.t4cof = 0.25 * (3.0 * s.d3 + s.cc1 * (12.0 * s.d2 + 10.0 * cc1sq));
    s.t5cof = 0.2 * (3.0 * s.d4 + 12.0 * s.cc1 * s.d3 + 6.0 * s.d2 * s.d2 + 15.0 * cc1sq * (2.0 * s.d2 + cc1sq));
  }
  return s;
}

# Position in TEME, km, t minutes after the element epoch; nil if the orbit has decayed or broken down.
var sgp4 = func(s, t) {
  var xmdf = s.mo + s.mdot * t;
  var argpdf = s.argpo + s.argpdot * t;
  var nodedf = s.nodeo + s.nodedot * t;
  var argpm = argpdf;
  var mm = xmdf;
  var t2 = t * t;
  var nodem = nodedf + s.nodecf * t2;
  var tempa = 1.0 - s.cc1 * t;
  var tempe = s.bstar * s.cc4 * t;
  var templ = s.t2cof * t2;
  if (s.isimp != 1) {
    var delomg = s.omgcof * t;
    var dmt = 1.0 + s.eta * math.cos(xmdf);
    var delm = s.xmcof * (dmt * dmt * dmt - s.delmo);
    var tmp = delomg + delm;
    mm = xmdf + tmp;
    argpm = argpdf - tmp;
    var t3 = t2 * t;
    var t4 = t3 * t;
    tempa = tempa - s.d2 * t2 - s.d3 * t3 - s.d4 * t4;
    tempe = tempe + s.bstar * s.cc5 * (math.sin(mm) - s.sinmao);
    templ = templ + s.t3cof * t3 + t4 * (s.t4cof + t * s.t5cof);
  }
  var nm = s.no_unkozai;
  var em = s.ecco;
  var inclm = s.inclo;
  if (nm <= 0.0) return nil;
  var am = math.pow(XKE / nm, X2O3) * tempa * tempa;
  nm = XKE / math.pow(am, 1.5);
  em = em - tempe;
  if (em >= 1.0 or em < -0.001) return nil;
  if (em < 1.0e-6) em = 1.0e-6;
  mm = mm + s.no_unkozai * templ;
  var xlm = mm + argpm + nodem;
  nodem = math.fmod(nodem, TWOPI);
  argpm = fmodp(argpm, TWOPI);
  xlm = fmodp(xlm, TWOPI);
  mm = fmodp(xlm - argpm - nodem, TWOPI);
  var sinip = math.sin(inclm);
  var cosip = math.cos(inclm);
  var ep = em;
  var axnl = ep * math.cos(argpm);
  var temp = 1.0 / (am * (1.0 - ep * ep));
  var aynl = ep * math.sin(argpm) + temp * s.aycof;
  var xl = mm + argpm + nodem + temp * s.xlcof * axnl;
  var u = fmodp(xl - nodem, TWOPI);
  var eo1 = u;
  var tem5 = 9999.9;
  var ktr = 1;
  var sineo1 = 0;
  var coseo1 = 1;
  while (math.abs(tem5) >= 1.0e-12 and ktr <= 10) {
    sineo1 = math.sin(eo1);
    coseo1 = math.cos(eo1);
    tem5 = 1.0 - coseo1 * axnl - sineo1 * aynl;
    tem5 = (u - aynl * coseo1 + axnl * sineo1 - eo1) / tem5;
    if (math.abs(tem5) >= 0.95) tem5 = tem5 > 0.0 ? 0.95 : -0.95;
    eo1 = eo1 + tem5;
    ktr += 1;
  }
  var ecose = axnl * coseo1 + aynl * sineo1;
  var esine = axnl * sineo1 - aynl * coseo1;
  var el2 = axnl * axnl + aynl * aynl;
  var pl = am * (1.0 - el2);
  if (pl < 0.0) return nil;
  var rl = am * (1.0 - ecose);
  var betal = math.sqrt(1.0 - el2);
  temp = esine / (1.0 + betal);
  var sinu = am / rl * (sineo1 - aynl - axnl * temp);
  var cosu = am / rl * (coseo1 - axnl + aynl * temp);
  var su = math.atan2(sinu, cosu);
  var sin2u = (cosu + cosu) * sinu;
  var cos2u = 1.0 - 2.0 * sinu * sinu;
  temp = 1.0 / pl;
  var temp1 = 0.5 * J2 * temp;
  var temp2 = temp1 * temp;
  var mrt = rl * (1.0 - 1.5 * temp2 * betal * s.con41) + 0.5 * temp1 * s.x1mth2 * cos2u;
  if (mrt < 1.0) return nil;               # below the surface: decayed
  su = su - 0.25 * temp2 * s.x7thm1 * sin2u;
  var xnode = nodem + 1.5 * temp2 * cosip * sin2u;
  var xinc = inclm + 1.5 * temp2 * cosip * sinip * cos2u;
  var sinsu = math.sin(su);
  var cossu = math.cos(su);
  var snod = math.sin(xnode);
  var cnod = math.cos(xnode);
  var sini = math.sin(xinc);
  var cosi = math.cos(xinc);
  var xmx = -snod * cosi;
  var xmy = cnod * cosi;
  var mr = mrt * RE;
  return [mr * (xmx * sinsu + cnod * cossu), mr * (xmy * sinsu + snod * cossu), mr * (sini * sinsu)];
}

# ---- time and frames -----------------------------------------------------------------------------------
var jday = func(y, mo, d, h, mi, sec) {   # Vallado's jday, 1900-2100
  return 367.0 * y - math.floor(7 * (y + math.floor((mo + 9) / 12.0)) * 0.25) + math.floor(275 * mo / 9.0)
         + d + 1721013.5 + ((sec / 60.0 + mi) / 60.0 + h) / 24.0;
}
var gmst = func(jd) {                     # IAU-82 Greenwich mean sidereal time, rad (Vallado gstime)
  var t = (jd - 2451545.0) / 36525.0;
  var sec = -6.2e-6 * t * t * t + 0.093104 * t * t + (876600.0 * 3600 + 8640184.812866) * t + 67310.54841;
  return fmodp(sec * D2R_ / 240.0, TWOPI);
}
var teme_to_ecef = func(p, g) {           # km; rotation by GMST about z
  var c = math.cos(g); var s = math.sin(g);
  return [c * p[0] + s * p[1], -s * p[0] + c * p[1], p[2]];
}
var sun_ecef = func(jd, g) {              # unit vector to the sun, low precision (~0.01 deg)
  var n = jd - 2451545.0;
  var gm = (357.528 + 0.9856003 * n) * D2R_;
  var lam = (280.460 + 0.9856474 * n + 1.915 * math.sin(gm) + 0.020 * math.sin(2 * gm)) * D2R_;
  var eps = (23.439 - 0.0000004 * n) * D2R_;
  var x = math.cos(lam); var y = math.cos(eps) * math.sin(lam); var z = math.sin(eps) * math.sin(lam);
  var c = math.cos(g); var s = math.sin(g);
  return [c * x + s * y, -s * x + c * y, z];
}
var dot = func(a, b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }

# Apparent visual magnitude, or nil when not visible from the eye.
#  sat, obs: Earth-fixed km; up: unit local vertical at the eye; sun: unit vector to the sun.
#  Returns [mag, el (rad), range km, unit line-of-sight] when above the horizon and sunlit.
var EARTH_R = 6371.0;
var look = func(sat, obs, up, sun, std_mag, pressure_ratio) {
  var d = [sat[0] - obs[0], sat[1] - obs[1], sat[2] - obs[2]];
  var range = math.sqrt(dot(d, d));
  var u = [d[0] / range, d[1] / range, d[2] / range];
  # the Earth in the way? closest point of the eye-satellite segment to the centre
  var t = -dot(obs, u);
  if (t > 0 and t < range) {
    var c = [obs[0] + t * u[0], obs[1] + t * u[1], obs[2] + t * u[2]];
    if (dot(c, c) < EARTH_R * EARTH_R) return nil;
  }
  # in the Earth's shadow (cylinder behind the Earth)?
  var along = dot(sat, sun);
  if (along < 0 and dot(sat, sat) - along * along < RE * RE) return nil;
  var cp = -dot(sun, u);                   # cos phase angle (sun-satellite-eye)
  cp = math.max(-1, math.min(1, cp));
  var p = math.acos(cp);
  var f = math.sin(p) + (math.pi - p) * cp;
  if (f <= 1e-6) return nil;               # fully dark side towards us
  var mag = std_mag + 5 * math.log10(range / 1000.0) - 2.5 * math.log10(f);
  var el = math.asin(math.max(-1, math.min(1, dot(u, up))));
  if (el > 0) {                            # extinction through the air above the eye
    var ed = el / D2R_;
    var x = 1.0 / (math.sin(el) + 0.50572 * math.pow(ed + 6.07995, -1.6364));
    mag += 0.25 * x * pressure_ratio;
  }
  return [mag, el, range, u];
}

# Faintest magnitude drawn, the same sky model as SimGear's stars.cxx (repaint): [cutoff, factor].
var limiting_magnitude = func(sun_angle_rad, alt_m, darksky) {
  var sundeg = 90.0 - sun_angle_rad / D2R_;
  var mindeg = 0.0;
  if (alt_m >= 0) mindeg = -90.0 + math.asin(6371000.0 / (alt_m + 6371000.0)) / D2R_;
  if (sundeg > mindeg) return [0.0, 1.0];          # sun in view: SimGear draws no stars (phase 9)
  var musky = 0.0;
  if (sundeg >= -12.0 and sundeg < 0.0) musky = -1.057 * sundeg + darksky - 14.7528;
  if (sundeg >= -18.0 and sundeg < -12.0)
    musky = math.min(-0.0744 * sundeg * sundeg - 2.5768 * sundeg + darksky - 22.2768, darksky);
  if (sundeg < -18.0) musky = darksky;
  var magmax = musky >= 19.823 ? 0.383 * musky - 1.44 - 0.75 : 0.270 * musky + 0.80 - 0.75;
  var sa = sun_angle_rad;
  var h = math.pi / 2;
  if (sa > h + 7.5 * D2R_) return [magmax, sa > h + 9 * D2R_ ? 1.0 : 0.95];
  if (sa > h + 7.0 * D2R_) return [magmax, 0.9];
  if (sa > h + 6.5 * D2R_) return [magmax, 0.85];
  if (sa > h + 6.0 * D2R_) return [magmax, 0.8];
  if (sa > h + 5.5 * D2R_) return [magmax, 0.75];
  return [0.0, 0.7];                                # early dusk / late dawn
}

# ---- in FlightGear -------------------------------------------------------------------------------------
var LEVELS = 8;
# FlightGear leaves out models beyond about the visibility (bench, Dec 17: 50 km visibility drew a point at 40 km,
# not 60; 16 km drew 10 km, not 20), so the point sits at 40% of the visibility, 1 to 30 km out.
# 2026-12-23: the board (ALS) hazes models by distance like terrain, so a point 6 km out in a 16 km evening sky
# faded into the sky there (bench shows no haze). Stars aren't hazed, so the point sits close (300 m to 1.5 km),
# where the haze is next to nothing; the scale below keeps its size on screen the same.
var point_distance = func { return math.max(300, math.min(1500, 0.1 * (getprop("/environment/visibility-m") or 16000))); }
var sats = [];
var slots = [];
var scan_i = 0;
var last_sec = -1;
var frac_base = 0;
var status = "";
var root = nil;
var frame_timer = nil;
var assign_timer = nil;

var load = func(path) {
  var text = call(io.readfile, [path], nil, nil, var err = []);
  if (size(err) or text == nil) { report("no element file (" ~ path ~ ")"); return; }
  var bad = 0;
  var deep = 0;
  foreach (var line; split("\n", text)) {
    var f = split("|", line);
    if (size(f) < 11) continue;
    var r = { norad: num(f[0]), name: f[1], epoch: num(f[2]), bstar: num(f[3]), ecc: num(f[4]),
              argp: num(f[5]), incl: num(f[6]), ma: num(f[7]), n: num(f[8]), raan: num(f[9]), mag: num(f[10]) };
    if (r.epoch == nil or r.n == nil or r.n <= 0 or r.mag == nil) { bad += 1; continue; }
    var s = sgp4_init(r);
    if (s == nil) { deep += 1; continue; }
    s.name = r.name; s.norad = r.norad; s.std_mag = r.mag; s.vis = nil;
    append(sats, s);
  }
  report(sprintf("%d satellites loaded (%d deep-space and %d bad lines left out)", size(sats), deep, bad));
}

var sim_jd = func {   # sim UTC, with the fraction of a second from elapsed sim time
  var sec = getprop("/sim/time/utc/second");
  var el = getprop("/sim/time/elapsed-sec") or 0;
  if (sec != last_sec) { last_sec = sec; frac_base = el; }
  var frac = math.max(0, math.min(0.999, el - frac_base));
  return jday(getprop("/sim/time/utc/year"), getprop("/sim/time/utc/month"), getprop("/sim/time/utc/day"),
              getprop("/sim/time/utc/hour"), getprop("/sim/time/utc/minute"), sec + frac);
}

var eye = func {      # [Earth-fixed km, unit up, geo.Coord, altitude m]
  var x = getprop("/sim/current-view/viewer-x-m");
  var y = getprop("/sim/current-view/viewer-y-m");
  var z = getprop("/sim/current-view/viewer-z-m");
  var c = geo.Coord.new().set_xyz(x, y, z);
  var la = c.lat() * D2R_; var lo = c.lon() * D2R_;
  return [[x / 1000, y / 1000, z / 1000],
          [math.cos(la) * math.cos(lo), math.cos(la) * math.sin(lo), math.sin(la)], c, c.alt()];
}

var context = func {
  var jd = sim_jd();
  var g = gmst(jd);
  var e = eye();
  var p = (getprop("/environment/pressure-inhg") or 29.92) / 29.92;
  var lim = limiting_magnitude(getprop("/sim/time/sun-angle-rad") or 0, e[3],
                               getprop("/environment/darksky-brightness-magnitude") or 22.0);
  return { jd: jd, g: g, obs: e[0], up: e[1], coord: e[2], sun: sun_ecef(jd, g), p: p, cutoff: lim[0], factor: lim[1] };
}

var evaluate = func(s, cx) {
  var t = (cx.jd - s.epoch) * 1440.0;
  if (math.abs(t) > 30 * 1440) return nil;          # elements over 30 days old: no longer meaningful
  var pos = sgp4(s, t);
  if (pos == nil) return nil;
  var v = look(teme_to_ecef(pos, cx.g), cx.obs, cx.up, cx.sun, s.std_mag, cx.p);
  if (v == nil or v[0] >= cx.cutoff) return nil;
  return v;
}

var scan = func(cx) {                                # part of the catalogue each frame
  var n = size(sats);
  if (!n) return;
  for (var k = 0; k < math.min(n, 60); k += 1) {
    scan_i = math.mod(scan_i + 1, n);
    var s = sats[scan_i];
    s.vis = evaluate(s, cx);
  }
}

var place = func(slot, s, cx) {
  var v = evaluate(s, cx);
  if (v == nil or !getprop("/environment/mga-satellites/enabled")) { slot.level.setIntValue(0); return 0; }
  var obs = cx.obs;
  var u = v[3];
  var dist = point_distance();
  var c = geo.Coord.new().set_xyz(obs[0] * 1000 + u[0] * dist, obs[1] * 1000 + u[1] * dist, obs[2] * 1000 + u[2] * dist);
  slot.lat.setDoubleValue(c.lat());
  slot.lon.setDoubleValue(c.lon());
  slot.alt.setDoubleValue(c.alt() * M2FT);
  var nmag = (cx.cutoff - v[0]) / (cx.cutoff + 1.46);          # as stars.cxx: 0 at the cutoff, 1 at Sirius
  var lvl = math.ceil(math.min(1, nmag * cx.factor) * LEVELS);
  slot.level.setIntValue(math.max(1, math.min(LEVELS, lvl)));
  # about three pixels across (4x anti-aliasing softens a 2 px point to nothing), up to four for the brightest
  var px_rad = (getprop("/sim/current-view/field-of-view") or 55) * D2R_ / (getprop("/sim/startup/xsize") or 1280);
  var px = (getprop("/environment/mga-satellites/size-px") or 3.0) + math.max(0, math.min(1, -v[0] / 3));
  slot.scale.setDoubleValue(dist * px_rad * px * 0.5);
  s.vis = v;
  return 1;
}

var frame = func {
  var cx = context();
  scan(cx);
  foreach (var slot; slots) {
    if (slot.sat == nil) { slot.level.setIntValue(0); continue; }
    if (!place(slot, slot.sat, cx)) slot.sat = nil;
  }
}

var assign = func {                                  # 1 Hz: brightest visible satellites into the slots
  var vis = [];
  foreach (var s; sats) if (s.vis != nil) append(vis, s);
  vis = sort(vis, func(a, b) { a.vis[0] - b.vis[0] });
  var keep = {};
  for (var i = 0; i < size(vis) and i < size(slots); i += 1) keep[vis[i].norad] = vis[i];
  foreach (var slot; slots) {
    if (slot.sat != nil and contains(keep, slot.sat.norad)) delete(keep, slot.sat.norad);
    elsif (slot.sat != nil) slot.sat = nil;
  }
  foreach (var slot; slots) {
    if (slot.sat != nil) continue;
    var ks = keys(keep);
    if (!size(ks)) break;
    slot.sat = keep[ks[0]];
    delete(keep, ks[0]);
  }
  root.removeChildren("visible");
  for (var i = 0; i < size(vis) and i < 40; i += 1) {
    var s = vis[i];
    var n = root.getChild("visible", i, 1);
    var c = context();
    var u = s.vis[3];
    var e = geo.Coord.new().set_xyz(c.obs[0] * 1000, c.obs[1] * 1000, c.obs[2] * 1000);
    var tgt = geo.Coord.new().set_xyz((c.obs[0] + u[0] * 100) * 1000, (c.obs[1] + u[1] * 100) * 1000,
                                      (c.obs[2] + u[2] * 100) * 1000);
    n.setValues({ name: s.name, norad: s.norad, mag: int(s.vis[0] * 10) / 10.0, "el-deg": s.vis[1] / D2R_,
                  "az-deg": e.course_to(tgt), "range-km": int(s.vis[2]) });
  }
  root.getNode("visible-count", 1).setIntValue(size(vis));
  if (root.getValue("announce")) announce(vis);
}

# announce: one tip per satellite as it comes into view (at most one tip every 5 s), so a 2-minute check can
# tell "none up right now" from "not working"
var announced = {};
var last_tip = -100;
var COMPASS = ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"];
var announce = func(vis) {
  var now = getprop("/sim/time/elapsed-sec") or 0;
  if (now - last_tip < 5) return;
  for (var i = 0; i < size(vis) and i < 40; i += 1) {
    var s = vis[i];
    if (contains(announced, s.norad)) continue;
    var n = root.getChild("visible", i, 0);
    if (n == nil) continue;
    if ((n.getValue("el-deg") or 0) < 10) continue;    # low ones hide in the haze and behind the ground; wait
    announced[s.norad] = 1;
    var az = n.getValue("az-deg") or 0;
    var dir = COMPASS[math.mod(int((az + 22.5) / 45), 8)];
    tip(sprintf("Satellite in view: %s, %s, %d deg up", s.name, dir, int(n.getValue("el-deg"))));
    last_tip = now;
    return;
  }
}
var tip = func(t) {
  print("mga-satellites: ", t);
  if (contains(globals, "gui") and contains(gui, "popupTip")) gui.popupTip(t, 6);
}

var report = func(s) { if (s != status) { print("mga-satellites: ", s); status = s; setprop("/environment/mga-satellites/status", s); } }

var start = func {
  root = props.globals.getNode("/environment/mga-satellites", 1);
  if (root.getNode("enabled") == nil) root.getNode("enabled", 1).setBoolValue(1);
  var file = root.getValue("file");
  if (file == nil) { report("no element file given; off"); return; }
  load(file);
  if (!size(sats)) return;
  var newest = 0;
  foreach (var s; sats) newest = math.max(newest, s.epoch);
  var age = sim_jd() - newest;
  if (math.abs(age) > 14) report(sprintf("elements are %.0f days from the sim date: positions grow less accurate", age));
  var n = math.min(root.getValue("max-shown") or 24, 24);   # 24 slot models in the sky overlay
  var models = props.globals.getNode("/models", 1);
  # 2026-12-17: FlightGear's model manager doesn't look in the --data overlay, so "Models/mga-satellite/..."
  # wasn't found ("add_model: unable to find model") and no point was ever drawn, though the tips said a
  # satellite was up. The models sit beside this script in the overlay, so they're given by full path.
  var dot_dir = "Models/mga-satellite/";
  var me_file = getprop("/nasal/mgasats/file");
  if (me_file != nil) {
    var cut = -1;
    for (var k = size(me_file) - 1; k >= 0; k -= 1) if (me_file[k] == `/`) { cut = k; break; }
    if (cut >= 0) dot_dir = substr(me_file, 0, cut + 1) ~ "Models/mga-satellite/";   # (Nasal may not stat there)
  }
  for (var i = 0; i < n; i += 1) {
    var sn = root.getNode("slot[" ~ i ~ "]", 1);
    var slot = { sat: nil, lat: sn.getNode("latitude-deg", 1), lon: sn.getNode("longitude-deg", 1),
                 alt: sn.getNode("elevation-ft", 1), level: sn.getNode("level", 1), scale: sn.getNode("scale", 1) };
    slot.level.setIntValue(0); slot.scale.setDoubleValue(1); slot.lat.setDoubleValue(0);
    slot.lon.setDoubleValue(0); slot.alt.setDoubleValue(-10000);
    var m = nil;
    for (var k = 0; 1; k += 1) if (models.getChild("model", k, 0) == nil) { m = models.getChild("model", k, 1); break; }
    m.setValues({ "path": dot_dir ~ "dot-" ~ i ~ ".xml",
                  "latitude-deg-prop": slot.lat.getPath(), "longitude-deg-prop": slot.lon.getPath(),
                  "elevation-ft-prop": slot.alt.getPath(), "heading-deg": 0, "pitch-deg": 0, "roll-deg": 0 });
    m.getNode("load", 1).remove();
    sn.getNode("model-path", 1).setValue(m.getPath());
    append(slots, slot);
  }
  frame_timer = maketimer(0, frame);      # kept in the namespace: an unreferenced timer is garbage-collected
  assign_timer = maketimer(1, assign);
  frame_timer.start();
  assign_timer.start();
  if (status == "" or find("loaded", status) >= 0) report(sprintf("on: %d satellites, %d drawn at most", size(sats), n));
  if (root.getValue("announce"))
    tip(sprintf("Satellites: %d loaded. Each one that comes into view gets a tip like this.", size(sats)));
}

if (contains(globals, "setlistener") and contains(globals, "geo"))
  setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue() and root == nil) start(); }, 1, 0);
