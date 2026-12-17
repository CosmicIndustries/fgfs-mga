"""Published reference figures and strict verdict rules for the next-gen jets.

Strict-standard rules (aircraft/fleet-round/docs/STRICT-FLIGHT-TEST-AND-VALIDATION-STANDARD.md):

* A performance test can only PASS or FAIL against a figure that was published by
  the manufacturer, the operator or a named reporter quoting them. Every figure
  here carries its source, the exact wording and the date it was read.
* Where nothing has been published, the test is BLOCKED (UNCHARACTERIZED) and
  reports the measured value and its difference from the model's own design
  target. A model's own target is never used as an acceptance criterion.
* A figure published as a maximum ("up to Mach 0.95", "Mach 6") is checked with a
  two-sided band. A figure published only as a minimum ("Mach 2+") is checked
  one-sided and the result says so; it never claims the upper end is validated.
* Band width: half of the last published digit (the rounding the figure itself
  carries), or +/-2 % of the figure, whichever is larger. This is a documented
  engineering assumption, fixed before the rerun, and must not be widened after
  seeing a result without a recorded change review.
* Takeoff: no liftoff speed or ground roll has been published for any of these
  aircraft, so takeoff performance is BLOCKED for all eleven. Where a stall speed
  is published, liftoff below it is a hard FAIL (one-sided physical floor: the
  aircraft cannot fly at 1 g below its stall speed).

Searches for the figures below were made on 2026-12-17. "None found" means no
primary or attributed figure was found, not that none exists.
"""
from __future__ import annotations

import math
from typing import Optional

# Minimum relative half-width of a two-sided band.
MIN_RELATIVE_BAND = 0.02

PASS, FAIL, BLOCKED = "PASS", "FAIL", "BLOCKED"


def ref(kind, mach, resolution, source, url, wording, altitude_ft=None, note=""):
    return {"kind": kind, "mach": mach, "resolution": resolution, "source": source, "url": url,
            "wording": wording, "altitude_ft": altitude_ft, "note": note, "read": "2026-12-17"}


# Maximum (or minimum) speed figures that apply to the top-speed test.
TOP_SPEED = {
    "f47": ref("min", 2.0, 1.0, "US Air Force F-47 graphic, as reported by Aviation Week",
               "https://aviationweek.com/defense/aircraft-propulsion/f-47-program-details-revealed-new-graphic",
               "a top speed over Mach 2", note="published as a minimum only; no maximum published"),
    "fury": ref("max", 0.95, 0.01, "Blue Force Technologies design target, reported by The War Zone",
                "https://www.twz.com/the-rise-of-fury",
                "transonic speeds of up to around Mach 0.95", note="design target, not a demonstrated figure"),
    # No published figure found:
    "b21": None, "rq180": None, "faxx": None, "yfq42": None, "vectis": None,
    "x59": None,   # NASA publishes cruise only (see CRUISE_SPEED); "Mach 1.5" appears only in secondary sources
    "x57": None,   # NASA publishes cruise and stall only
    "x66": None,   # only a design cruise of Mach 0.80 in secondary sources
    "sr72": None,  # turbine-mode top speed (Mach 3 at 60,000 ft) is a model estimate; Mach 6 is in HYPERSONIC
}

# SR-72 overall speed, checked by the scramjet run.
HYPERSONIC = {
    "sr72": ref("max", 6.0, 1.0, "Lockheed Martin release of 1 Nov 2013, reported by Air & Space Forces Magazine",
                "https://www.airandspaceforces.com/lockheed-martin-discloses-work-on-sr-72-mach-6-aircraft/",
                "designed to travel at six times the speed of sound",
                note="concept figure for an unconfirmed program; no altitude published"),
}

# Published design cruise that is checked as a steady supersonic speed.
CRUISE_SPEED = {
    "x59": ref("max", 1.4, 0.1, "NASA Low-Boom Flight Demonstrator lithograph",
               "https://www.nasa.gov/wp-content/uploads/2018/07/lbfd_litho-v8.pdf",
               "Cruise altitude 55,000 feet; cruise Mach number Mach 1.4", altitude_ft=55000,
               note="design cruise, two-sided"),
}

# Takeoff figures. None of the eleven has a published liftoff speed or ground roll.
TAKEOFF = {name: None for name in ("b21", "rq180", "f47", "sr72", "fury", "yfq42", "faxx", "x59", "vectis", "x66")}
TAKEOFF["x57"] = {"stall_kt": 58.0, "source": "NASA X-57 lithograph (Mod IV)",
                  "url": "https://www.nasa.gov/wp-content/uploads/2018/07/x-57-litho-print-v4.pdf",
                  "wording": "Stall speed 58 knots (67 mph)", "read": "2026-12-17",
                  "liftoff_band_kt": None, "ground_roll_max_ft": None}


def band(reference: dict) -> tuple[float, float]:
    """Return the acceptance band (low, high) for a published figure."""
    value = float(reference["mach"])
    if reference["kind"] == "min":
        return value, math.inf
    half = max(0.5 * float(reference["resolution"]), MIN_RELATIVE_BAND * value)
    return value - half, value + half


def _pct(measured: float, value: float) -> str:
    return "%+.1f%%" % (100.0 * (measured - value) / value)


def speed_verdict(reference: Optional[dict], measured_mach: Optional[float],
                  model_target: Optional[float] = None) -> tuple[str, str]:
    """Verdict for a steady speed against a published figure.

    measured_mach must be a stabilized-window mean, never a transient peak; pass
    None when no stabilized window exists (that is a FAIL whenever a published
    figure exists, because the aircraft did not demonstrate a steady speed).
    """
    target_text = ""
    if model_target is not None and measured_mach is not None:
        target_text = "; model's own design target Mach %.3f (%s, not an acceptance criterion)" % (
            model_target, _pct(measured_mach, model_target))
    if reference is None:
        if measured_mach is None:
            return BLOCKED, "UNCHARACTERIZED: no published figure, and no steady window was demonstrated"
        return BLOCKED, "UNCHARACTERIZED: no published figure; measured steady Mach %.3f%s" % (
            measured_mach, target_text)
    lo, hi = band(reference)
    src = '%s: "%s"' % (reference["source"], reference["wording"])
    if measured_mach is None:
        return FAIL, "no steady window demonstrated; published %s" % src
    if reference["kind"] == "min":
        ok = measured_mach >= lo
        return (PASS if ok else FAIL), (
            "steady Mach %.3f against published minimum Mach %.2f (%s); upper end UNCHARACTERIZED, "
            "no maximum published; %s" % (measured_mach, lo, _pct(measured_mach, lo), src))
    ok = lo <= measured_mach <= hi
    if ok:
        miss = "inside band"
    elif measured_mach > hi:
        miss = "%.3f above the band" % (measured_mach - hi)
    else:
        miss = "%.3f below the band" % (lo - measured_mach)
    return (PASS if ok else FAIL), (
        "steady Mach %.3f against published Mach %.2f, band %.3f-%.3f (%s, %s); %s" % (
            measured_mach, reference["mach"], lo, hi, _pct(measured_mach, reference["mach"]), miss, src))


def takeoff_performance_verdict(reference: Optional[dict], liftoff_kt: float,
                                ground_roll_ft: float, rotate_kt: float) -> tuple[str, str]:
    """Verdict for takeoff performance against published takeoff figures."""
    measured = "liftoff %.0f kt (%+.0f kt past the model's %.0f kt rotation speed), ground roll %.0f ft" % (
        liftoff_kt, liftoff_kt - rotate_kt, rotate_kt, ground_roll_ft)
    if reference is None:
        return BLOCKED, "UNCHARACTERIZED: no published liftoff speed or ground roll; " + measured
    stall = reference.get("stall_kt")
    if stall is not None and liftoff_kt < stall:
        return FAIL, "%s is below the published stall speed %.0f kt (%s)" % (measured, stall, reference["source"])
    checks = []
    lb = reference.get("liftoff_band_kt")
    roll = reference.get("ground_roll_max_ft")
    if lb is not None:
        checks.append(lb[0] <= liftoff_kt <= lb[1])
    if roll is not None:
        checks.append(ground_roll_ft <= roll)
    floor = ("above the published stall speed %.0f kt (%s); " % (stall, reference["source"])) if stall else ""
    if not checks:
        return BLOCKED, "UNCHARACTERIZED: no published liftoff speed or ground roll; %s%s" % (floor, measured)
    return (PASS if all(checks) else FAIL), floor + measured
