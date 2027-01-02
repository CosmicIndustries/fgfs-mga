#!/usr/bin/env python3
"""Expected local times at KEZM (America/New_York) for tower-hours-test.nas, from Python's own
time-zone data: DST edges in 2026-2027, New Year's Eve, leap days, and 400 random minutes."""
import random
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

ny = ZoneInfo("America/New_York")
U = timezone.utc
pts = [datetime(2026, 3, 8, 6, 59, tzinfo=U), datetime(2026, 3, 8, 7, 0, tzinfo=U),
       datetime(2026, 11, 1, 5, 59, tzinfo=U), datetime(2026, 11, 1, 6, 0, tzinfo=U),
       datetime(2027, 3, 14, 6, 59, tzinfo=U), datetime(2027, 3, 14, 7, 0, tzinfo=U),
       datetime(2026, 12, 31, 23, 0, tzinfo=U), datetime(2027, 1, 1, 4, 59, tzinfo=U),
       datetime(2028, 2, 29, 12, 0, tzinfo=U), datetime(2000, 2, 29, 12, 0, tzinfo=U)]
rnd = random.Random(7)
base = datetime(2026, 1, 1, tzinfo=U)
pts += [base + timedelta(minutes=rnd.randrange(60 * 24 * 365 * 3)) for _ in range(400)]
rows = []
for u in pts:
    loc = u.astimezone(ny)
    rows.append(f"[{u.year},{u.month},{u.day},{u.hour},{u.minute},{(loc.weekday() + 1) % 7},"
                f"{loc.hour * 60 + loc.minute},{int(loc.utcoffset().total_seconds() // 3600)}]")
print("var CASES = [" + ",\n ".join(rows) + "];")
