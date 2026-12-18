#!/usr/bin/env python3
"""Tests for career_report.py (fgfs-mga, GPL-2.0-or-later). python3 -m unittest test_career_report"""
import io
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stdout

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import career_report as cr  # noqa: E402


def line(kind, amount, bal, **kw):
    d = {"schema": cr.SCHEMA, "utc": "2026-12-17T17:00:00Z", "kind": kind, "amount_cents": amount,
         "balance_cents": bal, "memo": kind}
    d.update(kw)
    return d


GOOD = [line("start", 50000, 50000), line("lesson", 25000, 75000, lesson="warrior-pattern"),
        line("rental", -5250, 69750, hobbs_tenths=3), line("mission", 180000, 249750),
        line("purchase", -30000, 219750)]


class T(unittest.TestCase):
    def write(self, rows):
        fd, p = tempfile.mkstemp(suffix=".jsonl")
        with os.fdopen(fd, "w") as fh:
            for r in rows:
                fh.write(json.dumps(r) + "\n")
        self.addCleanup(os.remove, p)
        return p

    def test_good_ledger_checks(self):
        self.assertEqual(cr.problems(cr.load(self.write(GOOD))), [])

    def test_summary(self):
        s = cr.summary(cr.load(self.write(GOOD)))
        self.assertEqual(s["balance_cents"], 219750)
        self.assertEqual(s["by_kind_cents"]["rental"], -5250)
        self.assertEqual(s["hobbs_hours"], 0.3)
        self.assertEqual(s["lessons"], 1)
        self.assertEqual(s["missions"], 1)

    def test_bad_balance_and_signs(self):
        bad = [line("start", 100, 100), line("lesson", 200, 250), line("rental", 50, 300, hobbs_tenths=1)]
        p = cr.problems(cr.load(self.write(bad)))
        self.assertTrue(any("balance 250 is not 100 + 200" in x for x in p), p)
        self.assertTrue(any("rental should be negative" in x for x in p), p)

    def test_text_and_check_exit(self):
        p = self.write(GOOD)
        out = io.StringIO()
        with redirect_stdout(out):
            self.assertEqual(cr.main([p]), 0)
            self.assertEqual(cr.main(["--check", p]), 0)
        self.assertIn("Balance $2,197.50", out.getvalue())
        self.assertIn("0.3 Hobbs", out.getvalue())

    def test_money(self):
        self.assertEqual(cr.money(-5250), "-$52.50")
        self.assertEqual(cr.money(123456789), "$1,234,567.89")


if __name__ == "__main__":
    unittest.main()
