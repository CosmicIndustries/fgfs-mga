#!/usr/bin/env python3
"""Offline tests for live-metar.py (which METAR source FlightGear is pointed at); no network needed.
The METAR lines are made up, laid out like real reports."""
import importlib.util, pathlib, unittest

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[2]
spec = importlib.util.spec_from_file_location("live_metar", REPO / "launcher/sky/live-metar.py")
lm = importlib.util.module_from_spec(spec); spec.loader.exec_module(lm)
ONE = "KEZM 241435Z AUTO 28009KT 10SM OVC012 08/06 A3012 RMK AO2\n"
TGFTP = "2026/12/24 14:35\nKEZM 241435Z AUTO 28009KT 10SM OVC012 08/06 A3012 RMK AO2\n"


def fake(answers):
    """answers: {host-path fragment: (status, body)}; anything else is not reached."""
    asked = []
    def fetch(url):
        asked.append(url)
        for k, v in answers.items():
            if k in url:
                return v
        return 0, "URLError"
    return fetch, asked


class Choose(unittest.TestCase):
    def test_first_source_with_one_report_wins(self):
        f, asked = fake({"api/data": (200, ONE)})
        tpl, note = lm.choose("KEZM", f)
        self.assertEqual(tpl, "https://aviationweather.gov/api/data/metar?ids=[station]")
        self.assertIn("KEZM 241435Z from aviationweather.gov", note)
        self.assertEqual(len(asked), 1)

    def test_newer_site_path_when_data_path_is_gone(self):
        f, _ = fake({"api/data": (404, "HTTP 404"), "api/site": (200, "METAR " + ONE)})
        tpl, note = lm.choose("KEZM", f)
        self.assertIn("/api/site/", tpl)
        self.assertIn("live METAR KEZM", note)

    def test_tgftp_when_aviationweather_refuses(self):
        f, _ = fake({"aviationweather": (403, "HTTP 403"), "tgftp": (200, TGFTP)})
        tpl, note = lm.choose("KEZM", f)
        self.assertIn("tgftp.nws.noaa.gov", tpl)
        self.assertIn("from NWS tgftp", note)

    def test_two_reports_in_one_answer_are_not_used(self):
        # FlightGear parses the whole answer as one METAR
        f, _ = fake({"api/data": (200, ONE + ONE.replace("1435Z", "1355Z")), "tgftp": (200, TGFTP)})
        tpl, _ = lm.choose("KEZM", f)
        self.assertIn("tgftp", tpl)

    def test_no_report_for_station_but_source_answers(self):
        f, _ = fake({"api/data": (204, ""), "api/site": (204, ""), "tgftp": (404, "HTTP 404")})
        tpl, note = lm.choose("KXYZ", f)
        self.assertIn("/api/data/", tpl)
        self.assertIn("no METAR from KXYZ", note)

    def test_nothing_answers_says_why(self):
        f, _ = fake({"aviationweather": (403, "HTTP 403")})
        tpl, note = lm.choose("KEZM", f)
        self.assertEqual(tpl, "")
        self.assertIn("aviationweather.gov: HTTP 403", note)
        self.assertEqual(note.count("aviationweather.gov: HTTP 403"), 1)
        self.assertIn("NWS tgftp: URLError", note)
        self.assertIn("set weather", note)

    def test_html_page_is_not_a_metar(self):
        f, _ = fake({"aviationweather": (200, "<html>maintenance</html>"), "tgftp": (200, TGFTP)})
        tpl, _ = lm.choose("KEZM", f)
        self.assertIn("tgftp", tpl)


class Main(unittest.TestCase):
    def test_not_an_airport_code(self):
        import io, contextlib
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            lm.main(["live-metar.py", "USS Nimitz cat-1"])
        lines = buf.getvalue().splitlines()
        self.assertEqual(lines[0], "")
        self.assertIn("not an airport code", lines[1])


if __name__ == "__main__":
    unittest.main()
