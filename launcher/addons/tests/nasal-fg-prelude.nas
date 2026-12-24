# The parts of FlightGear's own Nasal/math.nas that mga-lessons uses, for nasal-run (FlightGear adds
# these to the C math library at start-up). Copied from fgdata Nasal/math.nas, GPL-2.0-or-later.
math.abs = func(n) { n < 0 ? -n : n };
math.sgn = func(x) { x < 0 ? -1 : x > 0 };
math.clamp = func(value, min, max) { return (value < min) ? min : (value > max) ? max : value; };
math.mod = func(n, m) { var x = n - m * int(n/m); return x < 0 ? x + math.abs(m) : x; };
math.log10 = func(x) { math.ln(x) / math.ln(10) };
