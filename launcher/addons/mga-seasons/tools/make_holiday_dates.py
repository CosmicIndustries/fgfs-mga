#!/usr/bin/env python3
"""Write data/holiday-dates.xml for the holiday moons (mga-seasons, fgfs-mga, GPL-2.0-or-later).

    make_holiday_dates.py [FIRST LAST]      (default 2025 2045)

Dates that move from year to year, each from its own tradition's calendar:
  Hanukkah        Hebrew calendar (25 Kislev, eight days)                   python-holidays
  Eid al-Fitr     1 Shawwal, Umm al-Qura calendar (three days)              python-holidays
  Eid al-Adha     10 Dhu al-Hijjah, Umm al-Qura calendar (four days)        python-holidays
  Diwali          Hindu lunisolar calendar, India's date (Lakshmi Puja)     python-holidays (to 2035)
  Lunar New Year  Chinese calendar (Hong Kong Observatory table)            python-holidays
  Vesak           Buddhist lunisolar calendar, Singapore's date             python-holidays
  solstices and equinoxes  the instant, UTC                                 PyEphem
Moon-sighting traditions may keep Eid a day later than Umm al-Qura, and Diwali and Vesak dates
differ by country; the XML says which calendar each date comes from. Fixed days (Christmas,
Halloween and so on) and Easter and Pascha (Gregorian and Julian computus) are worked out in
holiday-moon.nas.
"""
import datetime
import os
import sys

import ephem
from holidays.calendars import buddhist, chinese, hebrew, hindu, islamic

def iso(d):
    return "%04d-%02d-%02d" % (d.year, d.month, d.day)

def main():
    first, last = (int(sys.argv[1]), int(sys.argv[2])) if len(sys.argv) > 2 else (2025, 2045)
    heb, isl, hin, bud, chi = (hebrew._HebrewLunisolar(), islamic._IslamicLunar(), hindu._HinduLunisolar(),
                               buddhist._BuddhistLunisolar(), chinese._ChineseLunisolar())
    rows = []
    def add(kind, d, days, source, tm=None):
        if d is None or not (first <= d.year <= last):
            return
        rows.append((iso(d), kind, days, source, tm))
    for y in range(first, last + 1):
        add("hanukkah", heb._get_holiday(hebrew.HANUKKAH, y), 8, "Hebrew calendar")
        for d, _ in isl.eid_al_fitr_dates(y):
            if d.year == y: add("eid-al-fitr", d, 3, "Umm al-Qura calendar")
        for d, _ in isl.eid_al_adha_dates(y):
            if d.year == y: add("eid-al-adha", d, 4, "Umm al-Qura calendar")
        if y <= 2035:
            dv = hin.diwali_india_date(y)
            add("diwali", dv[0] if isinstance(dv, tuple) else dv, 1, "Hindu lunisolar calendar (India)")
        ln = chi.lunar_new_year_date(y)
        add("lunar-new-year", ln[0] if isinstance(ln, tuple) else ln, 1, "Chinese calendar")
        vs = bud.vesak_date(y)
        add("vesak", vs[0] if isinstance(vs, tuple) else vs, 1, "Buddhist lunisolar calendar (Singapore)")
        start = ephem.Date("%d/1/1" % y)
        for kind, fn in (("march-equinox", ephem.next_vernal_equinox), ("june-solstice", ephem.next_summer_solstice),
                         ("september-equinox", ephem.next_autumnal_equinox), ("december-solstice", ephem.next_winter_solstice)):
            t = fn(start).datetime()
            add(kind, t.date(), 1, "PyEphem", t.hour * 3600 + t.minute * 60 + t.second)
    rows.sort()
    out = ['<?xml version="1.0" encoding="UTF-8"?>',
           "<!-- Written by tools/make_holiday_dates.py (%d-%d); do not edit by hand. Each date's calendar is in"
           " source; equinoxes and solstices are the UTC date and second of the instant. -->" % (first, last),
           "<PropertyList>", "  <first-year type=\"int\">%d</first-year>" % first, "  <last-year type=\"int\">%d</last-year>" % last]
    for d, kind, days, source, tm in rows:
        out.append('  <day><date>%s</date><kind>%s</kind><days type="int">%d</days>%s<source>%s</source></day>'
                   % (d, kind, days, "" if tm is None else '<utc-second type="int">%d</utc-second>' % tm, source))
    out.append("</PropertyList>")
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "holiday-dates.xml")
    with open(path, "w") as fh:
        fh.write("\n".join(out) + "\n")
    print("wrote %d dates to %s" % (len(rows), path))

if __name__ == "__main__":
    main()
