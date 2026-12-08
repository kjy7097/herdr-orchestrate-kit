#!/usr/bin/env python3
"""계정별 Claude 사용량을 읽는다 — /usage 화면과 같은 출처(api.anthropic.com/api/oauth/usage)를 그 계정의
로그인 토큰으로 부른다. 토큰은 읽기만 하고 갱신하지 않는다(갱신은 Claude Code가 한다). 맥·리눅스·Windows 공용.

  usage_api.py get <계정>          → JSON 한 줄(정규화된 값)
  usage_api.py refresh <계정> ...  → 캐시(~/.claude/orch-state/usage.json)에 저장
  계정: default(=~/.claude) 또는 $ORCH_ACCOUNTS_DIR/<이름>(기본 ~/.claude-accounts)

정규화: {"ok": true, "session": 13, "week": 88, "fable": 100,
         "session_reset_ts": epoch, "week_reset_ts": epoch, "fable_reset_ts": epoch, "ts": epoch, "src": "api"}
"""
import hashlib
import json
import os
import subprocess
import sys
import time
import urllib.request
from datetime import datetime

HOME = os.path.expanduser("~")
ACCOUNTS_DIR = os.environ.get("ORCH_ACCOUNTS_DIR") or os.path.join(HOME, ".claude-accounts")
STATE = os.path.join(HOME, ".claude", "orch-state")
CACHE = os.path.join(STATE, "usage.json")
URL = "https://api.anthropic.com/api/oauth/usage"


def config_dir(acct):
    return os.path.join(HOME, ".claude") if acct in ("", "default") else os.path.join(ACCOUNTS_DIR, acct)


def acct_from_env():
    d = os.environ.get("CLAUDE_CONFIG_DIR")
    if not d or os.path.realpath(d) == os.path.realpath(os.path.join(HOME, ".claude")):
        return "default"
    return os.path.basename(d.rstrip("/\\"))


def _creds_json(acct):
    """로그인 정보 JSON 문자열. 맥은 키체인(계정마다 항목이 따로), 그 밖은 설정 폴더의 .credentials.json."""
    if sys.platform == "darwin":
        svc = "Claude Code-credentials"
        if acct not in ("", "default"):
            svc += "-" + hashlib.sha256(config_dir(acct).encode()).hexdigest()[:8]
        try:
            r = subprocess.run(["security", "find-generic-password", "-s", svc, "-w"], capture_output=True, text=True, timeout=5)
            if r.returncode == 0 and r.stdout.strip():
                return r.stdout.strip()
        except (OSError, subprocess.SubprocessError):
            pass
    try:
        return open(os.path.join(config_dir(acct), ".credentials.json"), encoding="utf-8").read()
    except OSError:
        return None


def _ts(s):
    if not s:
        return None
    try:
        return datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


def get(acct):
    raw = _creds_json(acct)
    if not raw:
        return {"ok": False, "error": "no credentials", "ts": int(time.time())}
    try:
        oa = json.loads(raw)["claudeAiOauth"]
    except (ValueError, KeyError):
        return {"ok": False, "error": "bad credentials", "ts": int(time.time())}
    if oa.get("expiresAt") and oa["expiresAt"] / 1000 < time.time():
        return {"ok": False, "error": "token expired (session not used lately)", "ts": int(time.time())}
    req = urllib.request.Request(URL, headers={
        "Authorization": "Bearer " + oa["accessToken"], "anthropic-beta": "oauth-2025-04-20",
        "Content-Type": "application/json", "User-Agent": "herdr-orchestrate-usage/1"})
    try:
        with urllib.request.urlopen(req, timeout=10) as r:
            d = json.load(r)
    except Exception as e:      # 네트워크·401 등
        return {"ok": False, "error": "api: %s" % (getattr(e, "code", "") or type(e).__name__), "ts": int(time.time())}
    out = {"ok": True, "src": "api", "ts": int(time.time()), "api_ts": int(time.time())}
    for lim in d.get("limits") or []:
        kind, pct, rs = lim.get("kind"), lim.get("percent"), _ts(lim.get("resets_at"))
        model = (((lim.get("scope") or {}).get("model") or {}).get("display_name") or "")
        if kind == "session":
            out["session"], out["session_reset_ts"] = pct, rs
        elif kind == "weekly_all":
            out["week"], out["week_reset_ts"] = pct, rs
        elif kind == "weekly_scoped" and model.lower().startswith("fable"):
            out["fable"], out["fable_reset_ts"] = pct, rs
    if "session" not in out and d.get("five_hour"):
        out["session"], out["session_reset_ts"] = round(d["five_hour"].get("utilization") or 0), _ts(d["five_hour"].get("resets_at"))
    if "week" not in out and d.get("seven_day"):
        out["week"], out["week_reset_ts"] = round(d["seven_day"].get("utilization") or 0), _ts(d["seven_day"].get("resets_at"))
    if "session" not in out or "week" not in out:
        return {"ok": False, "error": "usage shape changed", "ts": int(time.time())}
    out.setdefault("fable", 0)                      # Fable 칸이 없으면 따로 제한이 없는 것
    out.setdefault("fable_reset_ts", out.get("week_reset_ts"))
    return out


def load():
    try:
        return json.load(open(CACHE, encoding="utf-8"))
    except (OSError, ValueError):
        return {}


def store(acct, val):
    os.makedirs(STATE, exist_ok=True)
    c = load()
    c[acct] = val
    tmp = CACHE + ".%d.tmp" % os.getpid()
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(c, f, ensure_ascii=False, indent=1)
    os.replace(tmp, CACHE)


def refresh(accts):
    for a in accts:
        v = get(a)
        old = load().get(a) or {}
        if str(v.get("error", "")).startswith("api: 401"):
            old_or_v = old if old.get("ok") else v
            old_or_v["api_401_ts"] = int(time.time())     # 장기 토큰 등: 30분 동안 다시 부르지 않는다(statusline.kick)
            if old.get("ok"):
                store(a, old_or_v)
                continue
            v = old_or_v
        if not v.get("ok") and old.get("ok"):
            if old.get("src") != "statusline":
                old["stale_error"] = v.get("error")     # 실패하면 마지막 값을 두고 실패만 표시
            v = old
        store(a, v)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "get"
    if cmd == "get":
        print(json.dumps(get(sys.argv[2] if len(sys.argv) > 2 else acct_from_env()), ensure_ascii=False))
    elif cmd == "refresh":
        refresh(sys.argv[2:] or [acct_from_env()])
    else:
        print(__doc__)
