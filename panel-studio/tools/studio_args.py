#!/usr/bin/env python3
"""studio_args.py: what fgfs-mga adds at launch from MGA Studio's saved choices. Plain Python, no Qt.

  studio_args.py weather [--peek]   the Weather Studio's plan for this flight, one option per line; a
                                    "next flight only" plan is switched off after it is read (not with --peek);
                                    with TAF turbulence on, the TAF is read now (not with --peek) and a line
                                    starting "# " says what it gave
  studio_args.py demo NAME          a Demo Studio demo: the aircraft word, then FlightGear options
  studio_args.py demos              the names of your own demos, one per line
Prints nothing and exits 0 when there is nothing to add; exits 2 with a reason on stderr when a saved file is
broken (fgfs-mga then flies without it and says so).
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from backend.studios import weather, demos, store  # noqa: E402


def main(argv):
    if not argv:
        sys.exit(__doc__)
    if argv[0] == "weather":
        p = store.read_json(weather.plan_path(), None)
        if not p:
            return 0
        try:
            plan = weather.validate_plan(p)
        except ValueError as e:
            print("Weather Studio plan not used: %s" % e, file=sys.stderr)
            return 2
        args = weather.plan_args(plan)
        if plan["apply"] != "off" and plan.get("taf_turbulence"):
            # the TAF's turbulence layers (5-groups) in force now, for launcher/sky/mga-taf.nas; lines starting
            # with "# " are notes for fgfs-mga's launch line
            if "--peek" in argv:
                args.append("# %s's TAF turbulence: read at launch" % plan["taf_station"])
            else:
                targs, note = weather.taf_sim_args(plan["taf_station"])
                args += targs + ["# " + note]
        if plan["apply"] == "next" and "--peek" not in argv:
            plan["apply"] = "off"
            store.write_json(weather.plan_path(), plan)
        print("\n".join(args))
        return 0
    if argv[0] == "demo" and len(argv) > 1:
        try:
            print("\n".join(demos.demo_args(demos.load(argv[1]))))
        except ValueError as e:
            print(str(e), file=sys.stderr)
            return 2
        return 0
    if argv[0] == "demos":
        for d in demos.own_demos():
            if "broken" not in d:
                print(d["name"])
        return 0
    sys.exit(__doc__)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
