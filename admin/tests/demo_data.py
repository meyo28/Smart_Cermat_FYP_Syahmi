#!/usr/bin/env python3
"""Fills the admin with believable demo data (for a presentation), or removes it.

    py -I admin/tests/demo_data.py add
    py -I admin/tests/demo_data.py remove

Demo feedback starts with "[demo]", and demo AI usage uses made-up install
codes, so `remove` deletes exactly what `add` created and nothing else.
"""
import hashlib
import os
import random
import re
import subprocess
import sys
import datetime as dt

MYSQL = os.environ.get("XAMPP", r"C:\xampp") + r"\mysql\bin\mysql.exe"
DB = "smartcermat_admin"
CONFIG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "config", "config.local.php")
INSTALLS = [f"demo-install-{i:02d}" for i in range(1, 9)]


def sql(q):
    out = subprocess.run([MYSQL, "-u", "root", "-N", "-B", DB, "-e", q], capture_output=True, text=True)
    if out.returncode != 0:
        sys.exit("SQL failed: " + out.stderr)
    return out.stdout.strip()


def esc(s):
    return s.replace("\\", "\\\\").replace("'", "\\'")


def salt():
    return re.search(r"'install_salt'\s*=>\s*'([^']*)'", open(CONFIG, encoding="utf-8").read()).group(1)


def ihash(install):
    return hashlib.sha256((salt() + "|" + install).encode()).hexdigest()


FEEDBACK = [
    ("idea", 5, "[demo] Love the Speak or Type feature! Could it also understand \"semalam\" and \"minggu lepas\"?"),
    ("bug", 3, "[demo] The loan reminder came a day late on my phone. Maybe battery saver was on?"),
    ("idea", 4, "[demo] Please add a dark mode toggle. (Edit: found it in Appearance, thanks!)"),
    ("other", 5, "[demo] Helped me see how much my PayLater plans really cost every month."),
    ("bug", 2, "[demo] Receipt scan did not read the total on a long Mydin receipt."),
    ("idea", 4, "[demo] Can I export my loans list as a PDF too?"),
    ("other", 4, "[demo] Nice articles. More about PTPTN please."),
    ("bug", 3, "[demo] Typing 1,200 as the amount shows an error."),
    ("idea", 5, "[demo] A weekly spending summary notification would be great."),
    ("other", 5, "[demo] Easy to use even for my parents."),
]


def add():
    remove(quiet=True)
    now = dt.datetime.now(dt.timezone.utc).replace(microsecond=0)
    rnd = random.Random(42)

    # AI usage over the last 14 days, busier on weekdays.
    rows = []
    tasks = [("chat", 0.45), ("quick_entry", 0.4), ("scan_receipt", 0.15)]
    for back in range(13, -1, -1):
        day = now - dt.timedelta(days=back)
        count = rnd.randint(3, 9) if day.weekday() < 5 else rnd.randint(1, 4)
        if back == 0:
            count = min(count, 5)
        for _ in range(count):
            r = rnd.random()
            task = tasks[0][0] if r < tasks[0][1] else tasks[1][0] if r < tasks[0][1] + tasks[1][1] else tasks[2][0]
            when = day.replace(hour=rnd.randint(8, 22), minute=rnd.randint(0, 59), second=rnd.randint(0, 59))
            if when > now:
                when = now - dt.timedelta(minutes=rnd.randint(1, 120))
            roll = rnd.random()
            status = 200 if roll < 0.88 else 429 if roll < 0.93 else 503 if roll < 0.97 else 500
            ms = rnd.randint(700, 3800) if status == 200 else rnd.randint(200, 1200)
            tin = rnd.randint(250, 1800) if status == 200 else None
            tout = rnd.randint(30, 260) if status == 200 else None
            model = "gemini-3.5-flash-lite" if rnd.random() < 0.85 else "gemini-3.6-flash"
            rows.append((when.strftime("%Y-%m-%d %H:%M:%S"), ihash(rnd.choice(INSTALLS)), task, model, status, ms, tin, tout))
    values = ",".join("('{}','{}','{}','{}',{},{},{},{})".format(
        w, h, t, m, s, ms, "NULL" if a is None else a, "NULL" if b is None else b) for w, h, t, m, s, ms, a, b in rows)
    sql("INSERT INTO ai_usage (created_at, install_hash, task, model, status, latency_ms, prompt_tokens, output_tokens) VALUES " + values)

    for i, (cat, rating, msg) in enumerate(FEEDBACK):
        when = (now - dt.timedelta(hours=rnd.randint(2, 200))).strftime("%Y-%m-%d %H:%M:%S")
        status = "new" if i < 4 else "read" if i < 7 else "resolved"
        sql("INSERT INTO feedback (install_hash, category, message, rating, app_version, status, created_at) VALUES "
            f"('{ihash(INSTALLS[i % len(INSTALLS)])}', '{cat}', '{esc(msg)}', {rating}, '1.0.{i % 3}', '{status}', '{when}')")
    print(f"Added {len(rows)} AI requests and {len(FEEDBACK)} feedback messages.")


def remove(quiet=False):
    hashes = ",".join(f"'{ihash(i)}'" for i in INSTALLS)
    sql(f"DELETE FROM ai_usage WHERE install_hash IN ({hashes})")
    sql("DELETE FROM feedback WHERE message LIKE '[demo]%'")
    if not quiet:
        print("Removed the demo data.")


if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in ("add", "remove"):
        sys.exit(__doc__)
    add() if sys.argv[1] == "add" else remove()
