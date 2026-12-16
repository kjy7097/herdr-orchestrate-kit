#!/usr/bin/env python3
"""Claude Code 상태줄(선택 기능). 계정 풀과 같은 사용량 캐시를 보여 준다. 설치: python3 install_statusline.py

  1줄: 폴더  모델 effort  컨텍스트 N% 막대
  2줄: 계정 │ 5시간 N% (리셋까지) │ 주간 N% (리셋까지) │ Fable N% (리셋까지)

5시간·주간은 Claude Code가 상태줄에 넘기는 rate_limits(대화를 한 번 주고받은 뒤부터 옴)를 먼저 쓰고 캐시에도 넣는다.
이 값은 로그인 토큰 종류와 상관없다(장기 토큰이라 사용량 API가 401인 기기도 됨).
Fable과 rate_limits가 아직 없을 때는 ~/.claude/orch-state/usage.json 캐시(계정 풀과 같은 파일)를 쓴다. 2분이 지났으면
백그라운드로 usage_api.py refresh를 띄우고 이번에는 있는 값을 보여 준다(상태줄이 느려지지 않게).
"""
import json
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import usage_api as U  # noqa: E402

TTL = 120
R, Y, G, D, B, X = "\033[31m", "\033[33m", "\033[32m", "\033[2m", "\033[1m", "\033[0m"


def _en():
    """출력 언어: ORCH_LANG 환경변수 → 사용자 설정(~/.config/herdr-orchestrate/config.sh)의 ORCH_LANG → LC_ALL·LC_MESSAGES·LANG."""
    v = (os.environ.get("ORCH_LANG") or "").strip().lower()
    if v not in ("ko", "en"):
        try:
            txt = open(os.path.join(os.path.expanduser("~"), ".config", "herdr-orchestrate", "config.sh"), encoding="utf-8").read()
            m = re.findall(r"^\s*(?:export\s+)?ORCH_LANG=[\"']?(\w+)", txt, re.M)
            v = m[-1].lower() if m else v
        except OSError:
            pass
    if v in ("ko", "en"):
        return v == "en"
    loc = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or ""
    return not loc.lower().startswith("ko")


EN = _en()


def color(p):
    return G if p < 70 else (Y if p < 90 else R)


def left(ts):
    if not ts:
        return "?"
    s = int(ts - time.time())
    if s <= 0:
        return "soon" if EN else "곧"
    d, h, m = s // 86400, s % 86400 // 3600, s % 3600 // 60
    return "%dd%dh" % (d, h) if d else ("%dh%02dm" % (h, m) if h else "%dm" % m)


def label(acct):
    f = os.path.join(U.HOME, ".claude.json") if acct == "default" else os.path.join(U.config_dir(acct), ".claude.json")
    try:
        oa = json.load(open(f, encoding="utf-8")).get("oauthAccount") or {}
        email, org = oa.get("emailAddress") or "", oa.get("organizationName") or ""
        return "%s·%s" % (email.split("@")[0] or acct, org) if org else (email or acct)
    except (OSError, ValueError):
        return acct


def kick(acct, u=None):
    """백그라운드 갱신(같은 계정을 여러 세션이 동시에 부르지 않게 30초 잠금, 401이면 30분 쉼)."""
    if u and time.time() - (u.get("api_401_ts") or 0) < 1800:
        return
    lock = os.path.join(U.STATE, "sl-%s.lock" % acct)
    try:
        if time.time() - os.path.getmtime(lock) < 30:
            return
    except OSError:
        pass
    try:
        os.makedirs(U.STATE, exist_ok=True)
        open(lock, "w").close()
        kw = {"stdin": subprocess.DEVNULL, "stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL}
        if os.name == "nt":
            kw["creationflags"] = 0x00000008 | 0x08000000      # DETACHED_PROCESS | CREATE_NO_WINDOW
        else:
            kw["start_new_session"] = True
        subprocess.Popen([sys.executable, os.path.join(HERE, "usage_api.py"), "refresh", acct], **kw)
    except OSError:
        pass


def main():
    try:                                     # Windows 파이프 기본 인코딩(cp949)에서 한글·막대 글자가 깨지지 않게
        sys.stdout.reconfigure(encoding="utf-8")
    except (AttributeError, ValueError):
        pass
    try:
        d = json.loads(sys.stdin.buffer.read().decode("utf-8", "replace") or "{}")
    except ValueError:
        d = {}
    cwd = d.get("cwd") or (d.get("workspace") or {}).get("current_dir") or ""
    model = (d.get("model") or {}).get("display_name") or "?"
    eff = (d.get("effort") or {}).get("level") or ""
    used = (d.get("context_window") or {}).get("used_percentage")
    name = os.path.basename(cwd.rstrip("/\\")) or cwd
    if used is not None:                        # 컨텍스트 창(이 대화가 모델 입력 한도 중 차지한 비율)
        pct = int(round(used))
        bar = "█" * (pct * 10 // 100) + "░" * (10 - pct * 10 // 100)
        ctx = "%s %s%d%%%s %s" % ("context" if EN else "컨텍스트", color(pct), pct, X, D + bar + X)
    else:
        ctx = "context -" if EN else "컨텍스트 -"
    line1 = "%s%s%s  %s%s%s%s  %s" % (B, name, X, B, model, X, (" " + eff) if eff else "", ctx)

    acct = U.acct_from_env()
    u = dict(U.load().get(acct) or {})
    rl = d.get("rate_limits") or {}
    if rl.get("five_hour") or rl.get("seven_day"):
        fh, sd = rl.get("five_hour") or {}, rl.get("seven_day") or {}
        live = dict(u) if u.get("ok") else {}
        live.update({"ok": True, "src": "statusline", "ts": int(time.time())})
        live.pop("error", None)
        live.pop("stale_error", None)
        if fh.get("used_percentage") is not None:
            live["session"], live["session_reset_ts"] = int(round(fh["used_percentage"])), fh.get("resets_at")
        if sd.get("used_percentage") is not None:
            live["week"], live["week_reset_ts"] = int(round(sd["used_percentage"])), sd.get("resets_at")
        if "session" in live and "week" in live:
            if "fable" not in live:              # rate_limits에는 Fable이 없다 — API로 읽기 전까지 모름
                live["fable_unknown"] = True
            if time.time() - u.get("ts", 0) > 30:        # 캐시에는 30초에 한 번만 쓴다
                try:
                    U.store(acct, live)
                except OSError:
                    pass
            u = live
    # 상태줄이 ts를 계속 새로 찍으므로, API로 읽은 지(api_ts) 오래됐는지로 판단한다(Fable 값이 거기서만 온다)
    if not u or time.time() - (u.get("api_ts") or 0) > TTL or u.get("fable_unknown"):
        kick(acct, u)
    parts = [B + label(acct) + X]
    if u.get("ok"):
        for key, title in (("session", "5h" if EN else "5시간"), ("week", "week" if EN else "주간"), ("fable", "Fable")):
            p = u.get(key)
            if p is None or (key == "fable" and u.get("fable_unknown")):
                continue
            parts.append("%s %s%d%%%s %s(%s)%s" % (title, color(p), p, X, D, left(u.get(key + "_reset_ts")), X))
        age = int((time.time() - u.get("ts", 0)) / 60)
        if age >= 5 or u.get("stale_error"):
            parts.append(D + ("as of %d min ago" if EN else "%d분 전 값") % age + X)
    else:
        if EN:
            parts.append(D + ("reading usage" if not u else "can't read usage: %s" % u.get("error", "?")) + X)
        else:
            parts.append(D + ("사용량 읽는 중" if not u else "사용량 못 읽음: %s" % u.get("error", "?")) + X)
    print(line1)
    print(" │ ".join(parts))


if __name__ == "__main__":
    main()
