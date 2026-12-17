#!/usr/bin/env python3
"""Read mga-lessons results (fgfs-mga, GPL-2.0-or-later).

    lesson_report.py RESULT.json              print the debrief of one lesson
    lesson_report.py --check RESULT.json ...  check files against the mga-lesson-result/1 schema
    lesson_report.py --history [DIR]          one line per lesson flown, newest last, and the best
                                              score per lesson (DIR defaults to
                                              ~/.fgfs/Export/mga-lessons)
    lesson_report.py --json --history [DIR]   the same as JSON, for career mode

Results are written by the FlightGear add-on to $FG_HOME/Export/mga-lessons/. This tool only
reads them. Standard library only.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

SCHEMA = "mga-lesson-result/1"
GRADES = {"meets-standard", "not-yet", "incomplete", "not-graded"}
KINDS = {"band", "event", "report"}
OUTCOMES = {"complete", "touch-and-go", "go-around", "stopped by pilot", "timed out", "simulator closed",
            "replaced", "error", "stopped"}


def default_dir() -> Path:
    home = os.environ.get("FG_HOME") or str(Path.home() / ".fgfs")
    return Path(home) / "Export" / "mga-lessons"


def check(res: dict) -> list[str]:
    """Return a list of problems (empty when the result matches the schema)."""
    p: list[str] = []
    need = {"schema": str, "engine": str, "lesson": dict, "aircraft": dict, "started_utc": str,
            "finished_utc": str, "sim_seconds": (int, float), "outcome": str, "grade": str,
            "graded_count": int, "phases": list, "criteria": list, "metrics": dict, "notes": list,
            "coaching": list, "fdlas": dict}
    for k, t in need.items():
        if k not in res:
            p.append(f"missing {k}")
        elif not isinstance(res[k], t):
            p.append(f"{k} has the wrong type")
    if p:
        return p
    if res["schema"] != SCHEMA:
        p.append(f"schema is {res['schema']!r}, expected {SCHEMA!r}")
    if res["grade"] not in GRADES:
        p.append(f"unknown grade {res['grade']!r}")
    if res["outcome"] not in OUTCOMES:
        p.append(f"unknown outcome {res['outcome']!r}")
    score = res.get("score")
    if score is not None and not (isinstance(score, (int, float)) and 0 <= score <= 100):
        p.append(f"score out of range: {score!r}")
    for k in ("id", "title", "type", "version"):
        if k not in res["lesson"]:
            p.append(f"lesson.{k} missing")
    graded = 0
    for c in res["criteria"]:
        cid = c.get("id", "?")
        for k in ("id", "label", "kind", "graded", "unit", "source"):
            if k not in c:
                p.append(f"criterion {cid}: {k} missing")
        if c.get("kind") not in KINDS:
            p.append(f"criterion {cid}: unknown kind {c.get('kind')!r}")
        if not isinstance(c.get("graded"), bool):
            p.append(f"criterion {cid}: graded is not true/false")
        if c.get("kind") == "report":
            if c.get("pass") is not None:
                p.append(f"criterion {cid}: a report line has a pass value")
        elif not isinstance(c.get("pass"), bool):
            p.append(f"criterion {cid}: pass is not true/false")
        if c.get("graded") and c.get("kind") != "report":
            graded += 1
        if c.get("kind") == "band" and c.get("fraction") is not None and not 0 <= c["fraction"] <= 1:
            p.append(f"criterion {cid}: fraction out of range")
    if graded != res["graded_count"]:
        p.append(f"graded_count {res['graded_count']} but {graded} graded criteria")
    if res["grade"] == "meets-standard":
        missed = [c["id"] for c in res["criteria"] if c.get("graded") and c.get("kind") != "report" and not c.get("pass")]
        if missed:
            p.append(f"meets-standard with missed criteria {missed}")
    return p


def fmt_value(c: dict) -> str:
    v = c.get("value")
    if v is None:
        return "--"
    if c.get("kind") == "band":
        frac = c.get("fraction")
        rng = ""
        d = 1 if c.get("min") is not None and c.get("max") is not None and c["max"] - c["min"] < 10 else 0
        if c.get("min") is not None and c.get("max") is not None:
            rng = f" of the time in {c['min']:.{d}f}..{c['max']:.{d}f} {c.get('unit', '')}".rstrip()
        return f"{(frac or 0) * 100:.0f}%{rng} (mean {v:.{d}f})"
    if c.get("metric") == "nose-wheel-first" or c.get("id") == "mains-first":
        return "nose wheel first" if v else "yes"
    if isinstance(v, (int, float)) and str(c.get("unit", "")).startswith("of full scale"):
        return f"{v * 100:.0f}% {c['unit']}"     # ILS needles: 1.0 = full scale
    if isinstance(v, (int, float)):
        digits = 2 if c.get("unit") == "g" else 0
        return f"{v:.{digits}f} {c.get('unit', '')}".rstrip()
    return str(v)


def debrief(res: dict) -> str:
    g = {"meets-standard": "Meets the standard", "not-yet": "Not yet"}.get(res["grade"], res["grade"])
    score = "--" if res.get("score") is None else f"{res['score']:.0f}"
    apt = res.get("airport") or {}
    if apt and apt.get("destination"):
        where = f" from {apt.get('icao')} to {apt.get('destination')}"
    else:
        where = f" at {apt.get('icao')} runway {apt.get('runway')}" if apt else ""
    nav = (res.get("target") or {}).get("navaid") if isinstance(res.get("target"), dict) else None
    if nav:
        where += f" ({nav} {res['target'].get('frequency_mhz')}, DA {res['target'].get('decision_altitude_ft'):.0f})"
    out = [f"{res['lesson']['title']}{where}: {g}, score {score} ({res['outcome']})",
           f"  {res['aircraft'].get('id', '?')}, {res['started_utc']}, {res['sim_seconds'] / 60:.1f} min"]
    for c in res["criteria"]:
        if c["kind"] == "report" or not c["graded"]:
            mark = "  .."
        else:
            mark = "  OK" if c["pass"] else "  --"
        out.append(f"{mark} {c['label']}: {fmt_value(c)}")
    for n in res.get("notes", []):
        out.append(f"  note: {n}")
    if res.get("coaching"):
        out.append(f"  coach spoke {len(res['coaching'])} time(s); first: {res['coaching'][0]['text']}")
    return "\n".join(out)


def history(directory: Path) -> dict:
    path = directory / "history.jsonl"
    rows = []
    if path.is_file():
        for line in path.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line:
                continue
            try:
                rows.append(json.loads(line))
            except json.JSONDecodeError:
                continue
    best: dict[str, dict] = {}
    for r in rows:
        s = r.get("score")
        if s is None:
            continue
        b = best.get(r["lesson"])
        if b is None or s > b["score"]:
            best[r["lesson"]] = {"score": s, "grade": r.get("grade"), "started_utc": r.get("started_utc")}
    return {"lessons": rows, "best": best,
            "meets_standard": sum(1 for r in rows if r.get("grade") == "meets-standard")}


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("files", nargs="*", type=Path)
    ap.add_argument("--check", action="store_true", help="check the files against the schema")
    ap.add_argument("--history", nargs="?", const="", default=None, metavar="DIR")
    ap.add_argument("--json", action="store_true", help="with --history: print JSON")
    a = ap.parse_args(argv)
    if a.history is not None:
        h = history(Path(a.history) if a.history else default_dir())
        if a.json:
            print(json.dumps(h, indent=1))
            return 0
        for r in h["lessons"]:
            s = "--" if r.get("score") is None else f"{r['score']:.0f}"
            print(f"{r.get('started_utc', '?')}  {r['lesson']:<22} {s:>3}  {r.get('grade')}  missed: {', '.join(r.get('missed', [])) or 'none'}")
        for k, b in sorted(h["best"].items()):
            print(f"best {k}: {b['score']:.0f} ({b['grade']}, {b['started_utc']})")
        return 0
    if not a.files:
        ap.error("give a result file, or --history")
    bad = 0
    for f in a.files:
        try:
            res = json.loads(f.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as e:
            print(f"{f}: {e}", file=sys.stderr)
            bad = 1
            continue
        if a.check:
            problems = check(res)
            for p in problems:
                print(f"{f}: {p}", file=sys.stderr)
            bad |= bool(problems)
        else:
            print(debrief(res))
    return bad


if __name__ == "__main__":
    sys.exit(main())
