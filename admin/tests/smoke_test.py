#!/usr/bin/env python3
"""End-to-end test of the SmartCermat admin and its API, over real HTTP.

Needs XAMPP's Apache and MySQL running and `php admin/bin/setup.php` already
done. Uses only the Python standard library.

    py -I admin/tests/smoke_test.py

It makes its own temporary admin and test rows, deletes them afterwards, puts
every setting back, and checks Apache's error log for hidden PHP errors.
"""
import datetime as dt
import http.cookiejar
import json
import os
import re
import secrets
import subprocess
import sys
import traceback
import urllib.error
import urllib.parse
import urllib.request

BASE = os.environ.get("ADMIN_BASE", "http://localhost/FYP1/admin")
XAMPP = os.environ.get("XAMPP", r"C:\xampp")
MYSQL = XAMPP + r"\mysql\bin\mysql.exe"
PHP = XAMPP + r"\php\php.exe"
DB = "smartcermat_admin"
APACHE_LOG = XAMPP + r"\apache\logs\error.log"
CONFIG_TEST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "config", "config.test.php")
FAKE_URL = "http://localhost/FYP1/admin/tests/fake_gemini.php?path="
PASSWORD = "SmokeTest-2468"
MYT = dt.timezone(dt.timedelta(hours=8))


# ---------------------------------------------------------------- plumbing --
def sql(query):
    out = subprocess.run([MYSQL, "-u", "root", "-N", "-B", DB, "-e", query],
                         capture_output=True, text=True)
    if out.returncode != 0:
        raise RuntimeError("SQL failed: " + out.stderr.strip())
    return out.stdout.strip()


def esc(value):
    return str(value).replace("\\", "\\\\").replace("'", "\\'")


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


class Resp:
    def __init__(self, status, headers, body):
        self.status, self.headers, self.text = status, headers, body

    def json(self):
        return json.loads(self.text)


class Browser:
    """A client with its own cookies. It never follows redirects by itself."""

    def __init__(self):
        self.jar = http.cookiejar.CookieJar()
        self.opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(self.jar), NoRedirect)
        self._csrf = None

    def request(self, method, path, data=None, headers=None, raw=None):
        url = BASE + path
        body = raw
        hdrs = dict(headers or {})
        if data is not None:
            body = urllib.parse.urlencode(data, doseq=True).encode()
            hdrs.setdefault("Content-Type", "application/x-www-form-urlencoded")
        req = urllib.request.Request(url, data=body, method=method, headers=hdrs)
        try:
            with self.opener.open(req, timeout=40) as r:
                return Resp(r.status, r.headers, r.read().decode("utf-8", "replace"))
        except urllib.error.HTTPError as e:
            return Resp(e.code, e.headers, e.read().decode("utf-8", "replace"))

    def get(self, path, headers=None):
        return self.request("GET", path, headers=headers)

    def token(self, from_path):
        m = re.search(r'name="_csrf" value="([0-9a-f]+)"', self.get(from_path).text)
        if not m:
            raise AssertionError("no CSRF field on " + from_path)
        return m.group(1)

    def post(self, path, data, csrf_from="/dashboard.php", csrf=True):
        data = dict(data)
        if csrf:
            data["_csrf"] = self.token(csrf_from)
        return self.request("POST", path, data=data)

    def login(self, user, password=PASSWORD):
        r = self.post("/login.php", {"username": user, "password": password}, csrf_from="/login.php")
        return r

    def api(self, method, path, token, install=None, body=None, extra=None, raw=None):
        h = {"X-App-Token": token}
        if install:
            h["X-Install-Id"] = install
        h.update(extra or {})
        data = raw
        if body is not None:
            data = json.dumps(body).encode()
            h["Content-Type"] = "application/json"
        return self.request(method, path, headers=h, raw=data)


# --------------------------------------------------------------- test runner --
results = []


def test(fn):
    def run():
        try:
            fn()
            results.append((fn.__name__, True, ""))
            print("  PASS  " + fn.__name__)
        except Exception as e:  # noqa: BLE001
            detail = "".join(traceback.format_exception_only(type(e), e)).strip()
            tb = traceback.extract_tb(e.__traceback__)[-1]
            results.append((fn.__name__, False, f"{detail} (line {tb.lineno})"))
            print(f"  FAIL  {fn.__name__}: {detail} (line {tb.lineno})")
    run.__name__ = fn.__name__
    return run


def location(r):
    return r.headers.get("Location", "")


# ------------------------------------------------------------------- state --
state = {}


def setup():
    state["settings"] = dict(line.split("\t", 1) for line in sql("SELECT name, value FROM settings").splitlines())
    state["app_token"] = state["settings"]["app_token"]
    state["articles_before"] = int(sql("SELECT COUNT(*) FROM articles"))
    pw_hash = subprocess.run([PHP, "-r", f"echo password_hash('{PASSWORD}', PASSWORD_DEFAULT);"],
                             capture_output=True, text=True).stdout.strip()
    sql("DELETE FROM admins WHERE username LIKE 'smoke\\_%'")
    sql(f"INSERT INTO admins (username, display_name, password_hash, active, created_at) "
        f"VALUES ('smoke_admin', 'Smoke Test', '{esc(pw_hash)}', 1, UTC_TIMESTAMP())")
    sql("DELETE FROM login_attempts")
    state["log_size"] = os.path.getsize(APACHE_LOG) if os.path.exists(APACHE_LOG) else 0
    state["ai_marker"] = last_ai_id()
    state["admin"] = Browser()
    state["anon"] = Browser()
    r = state["admin"].login("smoke_admin")
    assert r.status == 302, f"could not sign in the test admin ({r.status})"


def write_fake_config(base=FAKE_URL, key="TEST_KEY"):
    with open(CONFIG_TEST, "w", encoding="utf-8") as f:
        f.write("<?php\nreturn " + json.dumps({"gemini_api_key": key, "gemini_base_url": base, "_any_ip": True}).replace("{", "[").replace("}", "]").replace('":', '" =>') + ";\n")


def cleanup():
    if os.path.exists(CONFIG_TEST):
        os.remove(CONFIG_TEST)
    sql("DELETE FROM articles WHERE title LIKE 'SMOKE%'")
    sql("DELETE FROM announcements WHERE title LIKE 'SMOKE%'")
    sql("DELETE FROM feedback WHERE message LIKE 'SMOKE%'")
    if "ai_marker" in state:
        sql(f"DELETE FROM ai_usage WHERE id > {state['ai_marker']}")
    sql("DELETE FROM admins WHERE username LIKE 'smoke\\_%'")
    sql("DELETE FROM login_attempts")
    sql("DELETE FROM audit_log WHERE admin_name LIKE 'smoke\\_%'")
    for name, value in state.get("settings", {}).items():
        sql(f"UPDATE settings SET value='{esc(value)}' WHERE name='{esc(name)}'")


def ai_rows_since(marker):
    return int(sql(f"SELECT COUNT(*) FROM ai_usage WHERE id > {marker}"))


def last_ai_id():
    return int(sql("SELECT COALESCE(MAX(id),0) FROM ai_usage"))


def set_ai(enabled=True, hourly=40, daily=2000):
    r = state["admin"].post("/settings.php", {
        "action": "ai", **({"ai_enabled": "1"} if enabled else {}),
        "ai_hourly_limit": str(hourly), "ai_daily_limit": str(daily),
        "ai_models": "gemini-3.5-flash-lite\ngemini-3.6-flash"}, csrf_from="/settings.php")
    assert r.status == 302, f"AI settings not saved ({r.status})"


def quick_body(text="makan nasi lemak 8 ringgit"):
    return {"contents": [{"parts": [{"text": f'You turn a note into a transaction.\nNote: "{text}"\nReply with JSON.'}]}]}


# -------------------------------------------------------------------- tests --
@test
def anonymous_visitors_are_kept_out():
    anon = state["anon"]
    r = anon.get("/dashboard.php")
    assert r.status == 302 and "login.php" in location(r), "dashboard should redirect to login"
    for p in ["articles.php", "settings.php", "admins.php", "feedback.php", "ai_usage.php", "audit.php", "announcements.php", "article_edit.php"]:
        r = anon.get("/" + p)
        assert r.status == 302, f"{p} reachable without login ({r.status})"
    for p in ["/inc/bootstrap.php", "/config/config.local.php", "/sql/schema.sql", "/bin/setup.php", "/inc/auth.php"]:
        assert anon.get(p).status == 403, f"{p} is readable from the web"
    assert anon.get("/login.php").status == 200


@test
def api_needs_the_app_token():
    anon = state["anon"]
    for p in ["/api/app_config.php", "/api/articles.php"]:
        assert anon.get(p).status == 401, p + " open without token"
        assert anon.api("GET", p, "wrong").status == 401, p + " accepts a wrong token"
    assert anon.api("GET", "/api/app_config.php", state["app_token"]).status == 200
    assert anon.api("POST", "/api/app_config.php", state["app_token"]).status == 405


@test
def login_rules():
    b = Browser()
    assert b.post("/login.php", {"username": "smoke_admin", "password": PASSWORD}, csrf=False).status == 400, "login accepted without CSRF token"
    r = b.post("/login.php", {"username": "smoke_admin", "password": "wrong-password-1"}, csrf_from="/login.php")
    assert r.status == 200 and "Wrong username or password" in r.text
    r = b.post("/login.php", {"username": "no_such_admin", "password": "wrong-password-1"}, csrf_from="/login.php")
    assert "Wrong username or password" in r.text, "login leaks which usernames exist"
    r = b.login("smoke_admin")
    assert r.status == 302 and "dashboard.php" in location(r)
    assert b.get("/dashboard.php").status == 200
    cookie = [c for c in b.jar if c.name == "SCADMIN"][0]
    assert cookie.has_nonstandard_attr("HttpOnly"), "session cookie is not HttpOnly"
    assert "/FYP1/admin" in cookie.path, "session cookie not limited to the admin folder"
    sql("DELETE FROM login_attempts")  # keep this test from tripping the lockout in later ones


@test
def every_page_loads():
    a = state["admin"]
    for p in ["dashboard", "articles", "article_edit", "announcements", "settings", "feedback", "ai_usage", "admins", "audit"]:
        r = a.get(f"/{p}.php")
        assert r.status == 200 and "</html>" in r.text, f"{p}.php failed ({r.status})"
        assert "SmartCermat" in r.text
        assert "Content-Security-Policy" in r.headers, f"{p}.php has no CSP"
    assert a.get("/assets/style.css").status == 200 and a.get("/assets/app.js").status == 200


@test
def setup_can_run_again_safely():
    out = subprocess.run([PHP, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "bin", "setup.php")],
                         capture_output=True, text=True)
    assert out.returncode == 0, out.stdout + out.stderr
    assert "already exists" in out.stdout and "Keeping the existing config" in out.stdout
    assert int(sql("SELECT COUNT(*) FROM articles")) == state["articles_before"], "setup duplicated the starter articles"
    assert sql("SELECT value FROM settings WHERE name='app_token'") == state["app_token"], "setup changed the app token"


@test
def articles_lifecycle_and_escaping():
    a, anon, tok = state["admin"], state["anon"], state["app_token"]
    title = "SMOKE <script>alert(1)</script> & co"
    r = a.post("/article_edit.php", {"id": "0", "title": title, "summary": "short", "body": "## Hi\n\nPara **bold**\n\n- a\n- b",
                                     "category": "Budgeting", "language": "en", "sort_order": "5", "status": "draft"}, csrf_from="/article_edit.php")
    assert r.status == 302, "article not saved"
    aid = int(sql("SELECT id FROM articles WHERE title LIKE 'SMOKE%' ORDER BY id DESC LIMIT 1"))

    api = lambda q="": anon.api("GET", "/api/articles.php" + q, tok).json()["articles"]
    assert aid not in [x["id"] for x in api()], "a draft leaked to the app"

    page = a.get("/articles.php?q=SMOKE").text
    assert "&lt;script&gt;" in page and "<script>alert(1)" not in page, "article title is not escaped in the admin"

    r = a.post("/articles.php", {"action": "toggle", "id": str(aid)}, csrf_from="/articles.php")
    assert r.status == 302
    mine = [x for x in api("?lang=en") if x["id"] == aid]
    assert mine and mine[0]["body"].startswith("## Hi") and mine[0]["category"] == "Budgeting"
    assert aid not in [x["id"] for x in api("?lang=ms")], "language filter ignored"

    a.post("/article_edit.php", {"id": str(aid), "title": "SMOKE renamed", "summary": "changed", "body": "New body", "category": "Saving",
                                 "language": "ms", "sort_order": "1", "status": "published"}, csrf_from="/article_edit.php?id=" + str(aid))
    mine = [x for x in api("?lang=ms") if x["id"] == aid]
    assert mine and mine[0]["title"] == "SMOKE renamed" and mine[0]["summary"] == "changed"

    r = a.post("/article_edit.php", {"id": "0", "title": "", "summary": "", "body": "", "category": "Nope", "language": "xx",
                                     "sort_order": "1", "status": "draft"}, csrf_from="/article_edit.php")
    assert r.status == 200 and "Title is required" in r.text and "Choose a category" in r.text and "Choose a language" in r.text

    a.post("/articles.php", {"action": "toggle", "id": str(aid)}, csrf_from="/articles.php")
    assert aid not in [x["id"] for x in api()], "unpublish did not hide the article"
    a.post("/articles.php", {"action": "delete", "id": str(aid)}, csrf_from="/articles.php")
    assert sql(f"SELECT COUNT(*) FROM articles WHERE id={aid}") == "0"


@test
def articles_search_is_not_injectable():
    a = state["admin"]
    for q in ["/articles.php?q=%27%20OR%201%3D1%20--%20", "/articles.php?status=draft%27--&lang=en%27", "/articles.php?q=%25%5F%5C", "/feedback.php?status=new%27"]:
        r = a.get(q)
        assert r.status == 200 and "</html>" in r.text, q
    assert a.get("/articles.php?page=99999").status == 200


@test
def announcements_show_only_when_live():
    a, anon, tok = state["admin"], state["anon"], state["app_token"]
    now = dt.datetime.now(MYT)
    fmt = lambda d: d.strftime("%Y-%m-%dT%H:%M")

    def create(title, starts="", ends="", active=True):
        data = {"action": "save", "id": "0", "title": title, "message": "msg", "level": "info", "starts_at": starts, "ends_at": ends}
        if active:
            data["active"] = "1"
        r = a.post("/announcements.php", data, csrf_from="/announcements.php")
        assert r.status == 302, f"{title} not saved"

    live = lambda: [x["title"] for x in anon.api("GET", "/api/app_config.php", tok).json()["announcements"]]
    create("SMOKE live")
    create("SMOKE future", starts=fmt(now + dt.timedelta(days=1)))
    create("SMOKE expired", starts=fmt(now - dt.timedelta(days=3)), ends=fmt(now - dt.timedelta(days=1)))
    create("SMOKE off", active=False)
    titles = live()
    assert "SMOKE live" in titles
    assert not {"SMOKE future", "SMOKE expired", "SMOKE off"} & set(titles), f"wrong ones shown: {titles}"

    r = a.post("/announcements.php", {"action": "save", "id": "0", "title": "SMOKE bad dates", "message": "m", "level": "info",
                                      "starts_at": fmt(now + dt.timedelta(days=2)), "ends_at": fmt(now + dt.timedelta(days=1)), "active": "1"}, csrf_from="/announcements.php")
    assert r.status == 200 and "after the start" in r.text

    aid = sql("SELECT id FROM announcements WHERE title='SMOKE live'")
    a.post("/announcements.php", {"action": "toggle", "id": aid}, csrf_from="/announcements.php")
    assert "SMOKE live" not in live(), "switching off did not hide it"
    a.post("/announcements.php", {"action": "delete", "id": aid}, csrf_from="/announcements.php")
    assert sql(f"SELECT COUNT(*) FROM announcements WHERE id={aid}") == "0"


@test
def loan_rules_are_validated_and_reach_the_app():
    a, anon, tok = state["admin"], state["anon"], state["app_token"]
    row = lambda i, name, n, bnpl=True: {f"providers[{i}][name]": name, f"providers[{i}][installments]": str(n), **({f"providers[{i}][bnpl]": "1"} if bnpl else {})}
    good = {"action": "loans", "watch": "25", "high": "40", "bnpl_count": "4", **row(0, "Atome", 3), **row(1, "Bank loan", 24, False)}
    r = a.post("/settings.php", good, csrf_from="/settings.php")
    assert r.status == 302
    cfg = anon.api("GET", "/api/app_config.php", tok).json()
    assert cfg["loan_thresholds"] == {"watch": 0.25, "high": 0.4, "bnpl_count": 4}, cfg["loan_thresholds"]
    assert cfg["loan_providers"] == [{"name": "Atome", "bnpl": True, "installments": 3}, {"name": "Bank loan", "bnpl": False, "installments": 24}]

    before = anon.api("GET", "/api/app_config.php", tok).json()["loan_thresholds"]
    bads = [
        ({**good, "watch": "50", "high": "40"}, "lower than"),
        ({**good, "watch": "0"}, "between 1% and 99%"),
        ({**good, "bnpl_count": "0"}, "whole number from 1 to 20"),
        ({**good, "bnpl_count": "abc"}, "whole number from 1 to 20"),
        ({"action": "loans", "watch": "20", "high": "35", "bnpl_count": "3", **row(0, "Dup", 3), **row(1, "dup", 3)}, "listed twice"),
        ({"action": "loans", "watch": "20", "high": "35", "bnpl_count": "3", **row(0, "Ok", 0)}, "1 to 360"),
        ({"action": "loans", "watch": "20", "high": "35", "bnpl_count": "3"}, "at least one"),
    ]
    for data, expect in bads:
        r = a.post("/settings.php", data, csrf_from="/settings.php")
        assert r.status == 200 and expect in r.text, f"expected '{expect}' for {data}"
    assert anon.api("GET", "/api/app_config.php", tok).json()["loan_thresholds"] == before, "a rejected form changed the settings"


@test
def ai_settings_are_validated():
    a = state["admin"]
    base = {"action": "ai", "ai_enabled": "1", "ai_hourly_limit": "30", "ai_daily_limit": "500", "ai_models": "gemini-3.5-flash-lite"}
    assert a.post("/settings.php", base, csrf_from="/settings.php").status == 302
    assert sql("SELECT value FROM settings WHERE name='ai_hourly_limit'") == "30"
    for patch, expect in [({"ai_hourly_limit": "0"}, "hourly limit"), ({"ai_daily_limit": "abc"}, "daily limit"),
                          ({"ai_models": ""}, "between 1 and 6"), ({"ai_models": "bad model!"}, "does not look like a model")]:
        r = a.post("/settings.php", {**base, **patch}, csrf_from="/settings.php")
        assert r.status == 200 and expect in r.text, f"expected '{expect}'"
    assert sql("SELECT value FROM settings WHERE name='ai_hourly_limit'") == "30", "a rejected form changed the settings"


@test
def app_token_rotation():
    a, anon = state["admin"], state["anon"]
    old = state["app_token"]
    r = a.post("/settings.php", {"action": "rotate_token"}, csrf_from="/settings.php")
    assert r.status == 302
    new = sql("SELECT value FROM settings WHERE name='app_token'")
    assert new != old and len(new) == 32
    assert anon.api("GET", "/api/app_config.php", old).status == 401, "old token still works"
    assert anon.api("GET", "/api/app_config.php", new).status == 200
    sql(f"UPDATE settings SET value='{old}' WHERE name='app_token'")
    assert anon.api("GET", "/api/app_config.php", old).status == 200


@test
def feedback_api_and_inbox():
    a, anon, tok = state["admin"], state["anon"], state["app_token"]
    inst = "smoke-" + secrets.token_hex(10)
    ok = lambda **kw: anon.api("POST", "/api/feedback.php", tok, inst, body={"message": "SMOKE <b>hello</b> world", "category": "idea", "app_version": "1.0.0", **kw})
    assert anon.api("POST", "/api/feedback.php", tok, body={"message": "SMOKE no install"}).status == 400, "install id not required"
    assert anon.api("POST", "/api/feedback.php", tok, "short", body={"message": "SMOKE short id"}).status == 400
    assert anon.api("POST", "/api/feedback.php", tok, inst, body={"message": "no"}).status == 422
    assert anon.api("POST", "/api/feedback.php", tok, inst, body={"message": "SMOKE " + "x" * 2100}).status == 422
    assert anon.api("POST", "/api/feedback.php", tok, inst, body={"message": "SMOKE rating", "rating": 9}).status == 422
    assert anon.api("POST", "/api/feedback.php", tok, inst, raw=b"not json").status == 400
    assert anon.api("POST", "/api/feedback.php", "wrong", inst, body={"message": "SMOKE x"}).status == 401
    assert ok(rating=4).status == 201
    row = sql("SELECT install_hash, category, rating, app_version, status FROM feedback WHERE message LIKE 'SMOKE <b>%' LIMIT 1").split("\t")
    assert inst not in "\t".join(row), "the raw install id was stored"
    assert len(row[0]) == 64 and row[1:] == ["idea", "4", "1.0.0", "new"], row
    for _ in range(4):
        assert ok().status == 201
    assert ok().status == 429, "no per-install rate limit"
    assert anon.api("POST", "/api/feedback.php", tok, "smoke-" + secrets.token_hex(10), body={"message": "SMOKE other install"}).status == 201

    page = a.get("/feedback.php").text
    assert "&lt;b&gt;hello&lt;/b&gt;" in page and "<b>hello</b>" not in page, "feedback is not escaped"
    fid = sql("SELECT id FROM feedback WHERE message LIKE 'SMOKE <b>%' ORDER BY id LIMIT 1")
    a.post("/feedback.php", {"action": "update", "id": fid, "status": "resolved", "admin_note": "done <i>ok</i>"}, csrf_from="/feedback.php")
    assert sql(f"SELECT status, admin_note FROM feedback WHERE id={fid}") == "resolved\tdone <i>ok</i>"
    a.post("/feedback.php", {"action": "delete", "id": fid}, csrf_from="/feedback.php")
    assert sql(f"SELECT COUNT(*) FROM feedback WHERE id={fid}") == "0"


@test
def gemini_proxy_forwards_and_records_numbers_only():
    anon, tok = state["anon"], state["app_token"]
    write_fake_config()
    set_ai(True, 40, 2000)
    inst = "smoke-" + secrets.token_hex(10)
    mark = last_ai_id()
    h = {"X-Task": "quick_entry"}
    r = anon.api("POST", "/api/gemini.php?model=gemini-3.5-flash-lite", tok, inst, body=quick_body(), extra=h)
    assert r.status == 200, r.text[:200]
    inner = json.loads(r.json()["candidates"][0]["content"]["parts"][0]["text"])
    assert inner["amount"] == 8.0 and inner["title"] == "Fake Entry", "the proxy did not pass the answer through"
    assert ai_rows_since(mark) == 1
    row = sql(f"SELECT task, model, status, prompt_tokens, output_tokens, latency_ms FROM ai_usage WHERE id > {mark}").split("\t")
    assert row[0] == "quick_entry" and row[1] == "gemini-3.5-flash-lite" and row[2] == "200"
    assert int(row[3]) > 0 and int(row[4]) == 20, row
    # Privacy: nothing the user typed may be stored anywhere in that row.
    everything = sql(f"SELECT CONCAT_WS('|', created_at, install_hash, task, model, status, latency_ms) FROM ai_usage WHERE id > {mark}")
    assert "nasi" not in everything.lower() and inst not in everything, "the usage log contains user content or the raw install id"
    cols = sql("SELECT COLUMN_NAME FROM information_schema.COLUMNS WHERE TABLE_SCHEMA='smartcermat_admin' AND TABLE_NAME='ai_usage'").split()
    assert not {"body", "prompt", "text", "response", "content", "message"} & set(cols), cols

    r = anon.api("POST", "/api/gemini.php?model=gemini-3.5-flash-lite", tok, inst, body={"contents": [{"parts": [{"text": "Read this receipt."}, {"inline_data": {"mime_type": "image/jpeg", "data": "AAAA"}}]}]}, extra={"X-Task": "scan_receipt"})
    assert r.status == 200


@test
def gemini_proxy_refuses_bad_requests():
    anon, tok = state["anon"], state["app_token"]
    write_fake_config()
    set_ai(True, 40, 2000)
    inst = "smoke-" + secrets.token_hex(10)
    url = "/api/gemini.php?model=gemini-3.5-flash-lite"
    assert anon.api("POST", url, "wrong", inst, body=quick_body()).status == 401
    assert anon.api("POST", url, tok, None, body=quick_body()).status == 400, "install id not required"
    assert anon.api("GET", url, tok, inst).status == 405
    assert anon.api("POST", "/api/gemini.php?model=gpt-5", tok, inst, body=quick_body()).status == 400, "unknown model allowed"
    assert anon.api("POST", "/api/gemini.php", tok, inst, body=quick_body()).status == 400, "missing model allowed"
    assert anon.api("POST", url, tok, inst, body={"foo": 1}).status == 400, "non-Gemini body accepted"
    assert anon.api("POST", url, tok, inst, raw=b"{not json").status == 400
    assert anon.api("POST", url, tok, inst, raw=b"").status == 400
    big = ("{\"contents\":[{\"parts\":[{\"text\":\"" + "a" * (13 * 1024 * 1024) + "\"}]}]}").encode()
    assert anon.api("POST", url, tok, inst, raw=big).status == 413, "an oversized body was accepted"


@test
def gemini_proxy_kill_switch_and_limits():
    a, anon, tok = state["admin"], state["anon"], state["app_token"]
    write_fake_config()
    url = "/api/gemini.php?model=gemini-3.5-flash-lite"

    set_ai(False, 40, 2000)
    inst = "smoke-" + secrets.token_hex(10)
    r = anon.api("POST", url, tok, inst, body=quick_body())
    assert r.status == 503 and r.json()["error"] == "ai_disabled"
    assert anon.api("GET", "/api/app_config.php", tok).json()["ai_enabled"] is False

    set_ai(True, 2, 2000)
    assert anon.api("GET", "/api/app_config.php", tok).json()["ai_enabled"] is True
    mark = last_ai_id()
    codes = [anon.api("POST", url, tok, inst, body=quick_body()).status for _ in range(4)]
    assert codes == [200, 200, 429, 429], f"hourly limit not enforced: {codes}"
    other = "smoke-" + secrets.token_hex(10)
    assert anon.api("POST", url, tok, other, body=quick_body()).status == 200, "one person's limit blocked another"
    assert sql(f"SELECT COUNT(*) FROM ai_usage WHERE id > {mark} AND status = 429") == "2", "refused requests were not logged"

    set_ai(True, 100, 1)
    daily_inst = "smoke-" + secrets.token_hex(10)
    # Everyone's requests today already exceed 1, so this must be refused.
    r = anon.api("POST", url, tok, daily_inst, body=quick_body())
    assert r.status == 429 and r.json()["error"] == "daily_limit", r.text[:200]
    set_ai(True, 40, 2000)


@test
def gemini_proxy_passes_upstream_failures_through():
    anon, tok = state["anon"], state["app_token"]
    write_fake_config()
    set_ai(True, 100, 5000)
    inst = "smoke-" + secrets.token_hex(10)
    url = "/api/gemini.php?model=gemini-3.6-flash"
    mark = last_ai_id()
    r = anon.api("POST", url, tok, inst, body=quick_body("FAKE_FAIL_500 8 ringgit"), extra={"X-Task": "chat"})
    assert r.status == 500 and "fake internal error" in r.text
    r = anon.api("POST", url, tok, inst, body=quick_body("FAKE_FAIL_429 8 ringgit"))
    assert r.status == 429 and "fake quota" in r.text, "upstream 429 not passed through"
    assert sql(f"SELECT GROUP_CONCAT(status ORDER BY id) FROM ai_usage WHERE id > {mark}") == "500,429"
    assert sql(f"SELECT COUNT(*) FROM ai_usage WHERE id > {mark} AND status=500 AND prompt_tokens IS NULL") == "1"

    write_fake_config(key="WRONG_KEY")
    assert anon.api("POST", url, tok, inst, body=quick_body()).status == 403, "the server did not use its own key"

    write_fake_config(base="http://127.0.0.1:9/nothing?path=")
    r = anon.api("POST", url, tok, inst, body=quick_body())
    assert r.status == 502 and r.json()["error"] == "upstream_unreachable"
    os.remove(CONFIG_TEST)
    no_key = Browser().api("POST", url, tok, inst, body=quick_body())
    cfg_key = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "config", "config.local.php"), encoding="utf-8").read()
    if "'gemini_api_key' => ''" in cfg_key:
        assert no_key.status == 503 and no_key.json()["error"] == "ai_not_configured", "no key should mean 'not configured'"


@test
def ai_usage_page_reflects_the_traffic():
    a = state["admin"]
    for days in (1, 7, 30):
        r = a.get(f"/ai_usage.php?days={days}")
        assert r.status == 200 and "Only numbers are recorded" in r.text
    assert "AI Coach" in a.get("/ai_usage.php?days=30").text or "Speak or Type" in a.get("/ai_usage.php?days=30").text
    assert a.get("/dashboard.php").status == 200


@test
def admin_management():
    a = state["admin"]
    def create(user, pw, name=""):
        return a.post("/admins.php", {"action": "create", "username": user, "display_name": name, "password": pw}, csrf_from="/admins.php")
    for user, pw, expect in [("smoke_helper", "short1", "at least 10"), ("smoke_helper", "onlyletterslong", "letter and one number"),
                             ("x", "StrongPass-12345", "3 to 50"), ("bad name!", "StrongPass-12345", "3 to 50"),
                             ("smoke_admin", "StrongPass-12345", "already taken")]:
        r = create(user, pw)
        assert r.status == 200 and expect in r.text, f"{user}/{pw}: expected '{expect}'"
    assert create("smoke_helper", "StrongPass-12345", "Helper").status == 302

    helper = Browser()
    assert helper.login("smoke_helper", "StrongPass-12345").status == 302
    assert helper.get("/dashboard.php").status == 200

    sql("DELETE FROM login_attempts")
    hid = sql("SELECT id FROM admins WHERE username='smoke_helper'")
    me = sql("SELECT id FROM admins WHERE username='smoke_admin'")
    a.post("/admins.php", {"action": "toggle", "id": me}, csrf_from="/admins.php")
    assert sql(f"SELECT active FROM admins WHERE id={me}") == "1", "an admin switched off their own account"

    a.post("/admins.php", {"action": "toggle", "id": hid}, csrf_from="/admins.php")
    r = helper.get("/dashboard.php")
    assert r.status == 302 and "login.php" in location(r), "a switched-off admin kept their session"
    r = Browser().login("smoke_helper", "StrongPass-12345")
    assert r.status == 200 and "Wrong username or password" in r.text, "a switched-off admin could sign in"

    sql("DELETE FROM login_attempts")
    a.post("/admins.php", {"action": "toggle", "id": hid}, csrf_from="/admins.php")
    a.post("/admins.php", {"action": "reset", "id": hid, "password": "weak"}, csrf_from="/admins.php")
    assert Browser().login("smoke_helper", "StrongPass-12345").status == 302, "a rejected reset still changed the password"
    a.post("/admins.php", {"action": "reset", "id": hid, "password": "BrandNewPass-9876"}, csrf_from="/admins.php")
    assert Browser().login("smoke_helper", "StrongPass-12345").status == 200
    assert Browser().login("smoke_helper", "BrandNewPass-9876").status == 302

    b = Browser(); b.login("smoke_helper", "BrandNewPass-9876")
    b.post("/admins.php", {"action": "change_own", "current": "wrong", "password": "AnotherPass-5555"}, csrf_from="/admins.php")
    assert Browser().login("smoke_helper", "AnotherPass-5555").status == 200, "password changed without the current password"
    b.post("/admins.php", {"action": "change_own", "current": "BrandNewPass-9876", "password": "AnotherPass-5555"}, csrf_from="/admins.php")
    assert Browser().login("smoke_helper", "AnotherPass-5555").status == 302
    assert "smoke_helper" in a.get("/audit.php").text
    sql("DELETE FROM login_attempts")


@test
def passwords_are_stored_hashed():
    row = sql("SELECT password_hash FROM admins WHERE username='smoke_admin'")
    assert row.startswith("$2y$") or row.startswith("$argon2"), "password is not stored with a strong hash"
    assert PASSWORD not in row


@test
def csrf_and_sessions():
    a = state["admin"]
    aid = None
    r = a.post("/article_edit.php", {"id": "0", "title": "SMOKE csrf", "summary": "", "body": "body", "category": "Budgeting",
                                     "language": "en", "sort_order": "1", "status": "draft"}, csrf_from="/article_edit.php")
    aid = sql("SELECT id FROM articles WHERE title='SMOKE csrf'")
    assert a.post("/articles.php", {"action": "delete", "id": aid}, csrf=False).status == 400, "delete accepted without a CSRF token"
    assert sql(f"SELECT COUNT(*) FROM articles WHERE id={aid}") == "1"
    r = a.request("POST", "/articles.php", data={"action": "delete", "id": aid, "_csrf": "0" * 64})
    assert r.status == 400, "delete accepted with a wrong CSRF token"
    assert a.request("GET", "/logout.php").status == 302
    assert a.get("/dashboard.php").status == 200, "a plain link signed the user out (logout CSRF)"
    assert a.post("/logout.php", {}).status == 302
    r = a.get("/dashboard.php")
    assert r.status == 302 and "login.php" in location(r), "still signed in after logout"
    assert a.login("smoke_admin").status == 302


@test
def login_is_throttled():
    b = Browser()
    for _ in range(5):
        b.post("/login.php", {"username": "smoke_throttle", "password": "nope-nope-1"}, csrf_from="/login.php")
    r = b.login("smoke_admin")
    assert r.status == 200 and "Too many failed attempts" in r.text, "no lockout after repeated failures"
    sql("DELETE FROM login_attempts")
    assert Browser().login("smoke_admin").status == 302


@test
def no_php_errors_were_logged():
    if not os.path.exists(APACHE_LOG):
        return
    with open(APACHE_LOG, "rb") as f:
        f.seek(state["log_size"])
        new = f.read().decode("utf-8", "replace")
    bad = [l for l in new.splitlines() if re.search(r"PHP (Warning|Notice|Deprecated|Fatal error|Parse error)", l) and "FYP1" in l]
    assert not bad, "PHP reported problems:\n" + "\n".join(bad[:5])


def main():
    print("SmartCermat admin smoke test against " + BASE)
    try:
        setup()
    except Exception as e:  # noqa: BLE001
        print("SETUP FAILED: ", e)
        cleanup()
        return 2
    try:
        tests = [anonymous_visitors_are_kept_out, api_needs_the_app_token, login_rules, every_page_loads, setup_can_run_again_safely,
                 articles_lifecycle_and_escaping, articles_search_is_not_injectable, announcements_show_only_when_live,
                 loan_rules_are_validated_and_reach_the_app, ai_settings_are_validated, app_token_rotation, feedback_api_and_inbox,
                 gemini_proxy_forwards_and_records_numbers_only, gemini_proxy_refuses_bad_requests, gemini_proxy_kill_switch_and_limits,
                 gemini_proxy_passes_upstream_failures_through, ai_usage_page_reflects_the_traffic, admin_management,
                 passwords_are_stored_hashed, csrf_and_sessions, login_is_throttled, no_php_errors_were_logged]
        for t in tests:
            t()
    finally:
        cleanup()
    failed = [r for r in results if not r[1]]
    print(f"\n{len(results) - len(failed)} passed, {len(failed)} failed")
    for name, _, why in failed:
        print(f"  - {name}: {why}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
