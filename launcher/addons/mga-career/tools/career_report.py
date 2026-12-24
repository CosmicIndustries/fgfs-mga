#!/usr/bin/env python3
"""Print your career statement from mga-career's ledger (fgfs-mga, GPL-2.0-or-later).

    career_report.py [LEDGER.jsonl]          a statement: balance, earned, spent, Hobbs, last lines
    career_report.py --json [LEDGER.jsonl]   the same numbers for programs
    career_report.py --check [LEDGER.jsonl]  check every line against the schema and that the
                                             running balance adds up; exit 1 if not
LEDGER defaults to ~/.fgfs/Export/mga-career/ledger.jsonl.
"""
import json
import os
import sys

SCHEMA = "mga-career-ledger/1"
KINDS = ("start", "lesson", "mission", "job", "rental", "purchase",
         "tax-estimate", "tax-federal", "tax-penalty", "tax-state")
REQUIRED = {"schema": str, "utc": str, "kind": str, "amount_cents": int, "balance_cents": int, "memo": str}


def load(path):
    lines = []
    with open(path, encoding="utf-8") as fh:
        for n, raw in enumerate(fh, 1):
            raw = raw.strip()
            if raw:
                lines.append((n, json.loads(raw)))
    return lines


def problems(lines):
    out = []
    bal = None
    for n, d in lines:
        for k, t in REQUIRED.items():
            if not isinstance(d.get(k), t) or isinstance(d.get(k), bool):
                out.append(f"line {n}: {k} missing or not {t.__name__}")
        if d.get("schema") != SCHEMA:
            out.append(f"line {n}: schema {d.get('schema')!r}, want {SCHEMA}")
        if d.get("kind") not in KINDS:
            out.append(f"line {n}: unknown kind {d.get('kind')!r}")
        a, b = d.get("amount_cents"), d.get("balance_cents")
        if isinstance(a, int) and isinstance(b, int):
            if bal is not None and bal + a != b:
                out.append(f"line {n}: balance {b} is not {bal} + {a}")
            bal = b
        k = d.get("kind")
        if k in ("rental", "purchase", "tax-estimate", "tax-penalty", "tax-state") and isinstance(a, int) and a > 0:
            out.append(f"line {n}: a {k} should be negative")
        if k in ("lesson", "mission", "job") and isinstance(a, int) and a < 0:
            out.append(f"line {n}: a {k} should be positive")
        if k == "rental" and not isinstance(d.get("hobbs_tenths"), int):
            out.append(f"line {n}: rental without hobbs_tenths")
    return out


def summary(lines):
    s = {"lines": len(lines), "balance_cents": 0, "by_kind_cents": {k: 0 for k in KINDS},
         "hobbs_hours": 0.0, "lessons": 0, "missions": 0, "purchases": []}
    for _, d in lines:
        k = d.get("kind")
        s["by_kind_cents"][k] = s["by_kind_cents"].get(k, 0) + d.get("amount_cents", 0)
        s["balance_cents"] = d.get("balance_cents", s["balance_cents"])
        if k == "rental":
            s["hobbs_hours"] += d.get("hobbs_tenths", 0) / 10
        elif k == "lesson":
            s["lessons"] += 1
        elif k == "mission":
            s["missions"] += 1
        elif k == "purchase":
            s["purchases"].append(d.get("memo", ""))
    s["hobbs_hours"] = round(s["hobbs_hours"], 1)
    return s


def money(c):
    return ("-" if c < 0 else "") + "${:,.2f}".format(abs(c) / 100)


def main(argv):
    mode = "text"
    args = [a for a in argv if not a.startswith("--")]
    if "--json" in argv:
        mode = "json"
    if "--check" in argv:
        mode = "check"
    path = args[0] if args else os.path.expanduser("~/.fgfs/Export/mga-career/ledger.jsonl")
    try:
        lines = load(path)
    except (OSError, ValueError) as e:
        print(f"can't read {path}: {e}", file=sys.stderr)
        return 1
    if mode == "check":
        p = problems(lines)
        for x in p:
            print(x)
        print(f"{len(lines)} lines, {'OK' if not p else str(len(p)) + ' problems'}")
        return 1 if p else 0
    s = summary(lines)
    if mode == "json":
        print(json.dumps(s, indent=2, sort_keys=True))
        return 0
    b = s["by_kind_cents"]
    print(f"Balance {money(s['balance_cents'])}")
    print(f"  earned: lessons {money(b['lesson'])} ({s['lessons']}), missions {money(b['mission'])} ({s['missions']})")
    print(f"  spent:  rental {money(-b['rental'])} for {s['hobbs_hours']:.1f} Hobbs, purchases {money(-b['purchase'])}")
    if s["purchases"]:
        print("  owned:  " + "; ".join(p.replace("Bought: ", "") for p in s["purchases"]))
    print("Last transactions:")
    for _, d in lines[-8:]:
        print(f"  {d.get('utc', '')}  {money(d.get('amount_cents', 0)):>11}  {d.get('memo', '')}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
