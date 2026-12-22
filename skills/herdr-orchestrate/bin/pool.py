#!/usr/bin/env python3
"""herdr-orchestrate 계정 풀(선택 기능): 이 기기의 여러 Claude 계정을 하나의 사용량처럼 써서
일꾼마다 여유가 있는 계정으로 배치한다. 계정이 하나(~/.claude)뿐이면 orch.sh가 이 기능을 켜지 않는다.

계정 추가: $ORCH_ACCOUNTS_DIR(기본 ~/.claude-accounts) 아래에 계정마다 폴더를 만들고
  CLAUDE_CONFIG_DIR=~/.claude-accounts/<이름> claude   → /login 으로 로그인한다.

  pool.py accounts                    풀에 든 계정(default + 로그인된 $ORCH_ACCOUNTS_DIR/*, ORCH_POOL_EXCLUDE 제외)
  pool.py refresh [--force]           계정별 /usage를 읽어 캐시(~/.claude/orch-state/usage.json) 갱신. TTL ORCH_USAGE_TTL(기본 600초)
  pool.py pick <fable|mythos|other> [선호]   여유가 가장 큰 계정 이름. 없으면 빈 줄. 선호 계정(호출한 세션)은 비슷하면 먼저
  pool.py mark <계정> <fable|all> <풀리는 epoch>   한도에 걸린 계정 기록(그 시각까지 고르지 않음)
  pool.py flagged <계정> <fable|all>  기록이 살아 있으면 종료 코드 0
  pool.py show                        사람이 볼 표

기준(환경변수로 바꿀 수 있음): 5시간 ORCH_MAX_SESSION=90, 주간 ORCH_MAX_WEEK=95, 주간 Fable ORCH_MAX_FABLE=95(%).
고르는 순서: 남은 양이 있는 계정 중 "주간 리셋이 가장 빠른 계정부터" 쓴다.
리셋이 먼 계정을 먼저 쓰면, 리셋이 가까운 계정의 남은 몫은 다 못 쓰고 리셋돼 버려진다.
리셋이 늦은 계정의 몫은 나중에 써도 사라지지 않으므로, 빠른 리셋부터 쓰는 것이 버려지는 양이 가장 적다.
  점수(시간) = 리셋까지 남은 시간 + 그 계정에서 도는 claude 수 × 3 − (지휘 세션 계정이면 2). 낮을수록 먼저.
  Fable 과제는 주간 Fable 리셋, 그 밖은 주간 전체 리셋 기준.
5시간·주간·Fable 상한(위 기준)을 넘은 계정은 리셋이 빨라도 고르지 않는다.
Fable 몫 지키기(ORCH_FABLE_RESERVE를 줄 때만, 예: 70): Fable도 주간 전체 한도를 같이 쓴다. Opus·Sonnet 과제가 Fable이 남은 계정의
주간 전체를 먼저 써 버리면 Fable 과제가 Opus로 밀린다. 그래서 Fable이 아닌 과제는 단계별로 보낸다.
  0단계: Fable이 바닥난 계정(어차피 Fable은 못 쓴다)  1단계: Fable이 남은 계정의 주간 전체 ORCH_FABLE_RESERVE% 미만
  2단계: Fable이 남은 계정의 나머지(다른 데가 다 막혔을 때만). 같은 단계 안에서는 리셋이 빠른 계정부터.
"""
import json
import os
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
ACCOUNTS_DIR = os.environ.get("ORCH_ACCOUNTS_DIR") or os.path.join(HOME, ".claude-accounts")
STATE = os.path.join(HOME, ".claude", "orch-state")
CACHE = os.path.join(STATE, "usage.json")
LOCK = os.path.join(STATE, "usage.lock")
HERE = os.path.dirname(os.path.abspath(__file__))
MAX_SESSION = int(os.environ.get("ORCH_MAX_SESSION", 90))
MAX_WEEK = int(os.environ.get("ORCH_MAX_WEEK", 95))
MAX_FABLE = int(os.environ.get("ORCH_MAX_FABLE", 95))
TTL = int(os.environ.get("ORCH_USAGE_TTL", 600))
RESERVE = int(os.environ.get("ORCH_FABLE_RESERVE") or 0)    # Fable이 남은 계정은 주간 전체를 이 %까지만 다른 모델에 쓴다. 0(기본)이면 끔
# 지휘자 계정 보호(선택): 일꾼이 지휘 세션 계정의 5시간 한도를 다 쓰면 지휘자와 대화를 못 한다. 지휘자가 도는 계정에는
# 5시간 사용이 CONDUCTOR_MAX% 미만 · 주간 사용이 CONDUCTOR_WEEK_MAX% 미만이고 그 계정에 도는 일꾼이 CONDUCTOR_WORKERS 미만일 때만 일꾼을 둔다.
CONDUCTOR = os.environ.get("ORCH_CONDUCTOR_ACCOUNT", "")   # 비우면 보호 없음 — 프로젝트 .orch/config.sh에서 켠다
CONDUCTOR_MAX = int(os.environ.get("ORCH_CONDUCTOR_MAX", 60))
CONDUCTOR_WORKERS = int(os.environ.get("ORCH_CONDUCTOR_WORKERS", 1))
CONDUCTOR_WEEK_MAX = int(os.environ.get("ORCH_CONDUCTOR_WEEK_MAX", 101))   # 주간 사용 상한(기본 꺼짐 — 프로젝트 config에서 켠다)


def accounts():
    out = ["default"]
    base = ACCOUNTS_DIR
    if os.path.isdir(base):
        for n in sorted(os.listdir(base)):
            f = os.path.join(base, n, ".claude.json")
            try:
                if (json.load(open(f)).get("oauthAccount") or {}).get("emailAddress"):
                    out.append(n)
            except (OSError, ValueError):
                pass
    skip = set((os.environ.get("ORCH_POOL_EXCLUDE") or "").split())
    return [a for a in out if a not in skip]


def load():
    try:
        return json.load(open(CACHE))
    except (OSError, ValueError):
        return {}


def save(c):
    os.makedirs(STATE, exist_ok=True)
    tmp = CACHE + ".tmp"
    json.dump(c, open(tmp, "w"), ensure_ascii=False, indent=1)
    os.replace(tmp, CACHE)


def refresh(force=False):
    c, now = load(), time.time()
    # ts가 아니라 api_ts(사용량 조회로 읽은 시각)로 본다. 상태줄이 ts를 30초마다 새로 찍어서, ts로 보면
    # 한 번 잘못 들어간 Fable 값(예: 한도 오판 뒤 100%)이 그 계정 세션이 도는 내내 남는다.
    def need(u):
        return force or not u.get("ok") or u.get("fable_unknown") or "fable" not in u or now - (u.get("api_ts") or 0) > TTL
    stale = [a for a in accounts() if need(c.get(a) or {})]
    if not stale:
        return c
    os.makedirs(STATE, exist_ok=True)
    try:                                   # 여러 지휘 세션이 동시에 읽지 않게
        os.mkdir(LOCK)
    except FileExistsError:
        if now - os.path.getmtime(LOCK) < 240:
            return c                       # 다른 쪽이 읽는 중: 있는 값을 쓴다
        os.rmdir(LOCK)
        os.mkdir(LOCK)
    try:
        sys.path.insert(0, HERE)
        import usage_api
        for a in stale:                    # 먼저 사용량 API(빠르고 Windows도 됨), 안 되면 /usage 화면 읽기(맥·리눅스)
            got = usage_api.get(a)
            if got.get("ok") or os.name == "nt":
                c = load()
                if not got.get("ok") and (c.get(a) or {}).get("ok"):
                    c[a]["stale_error"] = got.get("error")
                else:
                    c[a] = got
                save(c)
                continue
            try:
                r = subprocess.run([sys.executable, os.path.join(HERE, "usage_probe.py"), a],
                                   capture_output=True, text=True, timeout=60)
                got = json.loads(r.stdout or "{}").get(a) or {"ok": False, "error": "no output"}
            except (subprocess.TimeoutExpired, ValueError) as e:
                got = {"ok": False, "error": "probe failed: %s" % type(e).__name__, "ts": int(time.time())}
            got.setdefault("ts", int(time.time()))
            if got.get("ok"):
                got["api_ts"] = got["ts"]
            c = load()
            c[a] = got
            save(c)
    finally:
        try:
            os.rmdir(LOCK)
        except OSError:
            pass
    return load()


MONTHS = {m: i for i, m in enumerate(["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"], 1)}


def reset_ts(text, base):
    """'4:50am', 'Nov 30 at 12pm', 'Dec 2 at 9pm', 'Nov 30 at 11:59am' → epoch(이 기기 시간대 = 화면의 시간대).
    base는 /usage를 읽은 시각. 못 읽으면 None."""
    import datetime as D
    import re
    if not text:
        return None
    m = re.search(r"(?:([A-Za-z]{3})[a-z]*\.?\s+(\d{1,2})(?:,?\s+\d{4})?\s*(?:at\s+)?)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)", text, re.I)
    if not m:
        return None
    mon, day, h, mi, ap = m.groups()
    h = int(h) % 12 + (12 if ap.lower() == "pm" else 0)
    now = D.datetime.fromtimestamp(base)
    try:
        if mon:
            d = D.datetime(now.year, MONTHS[mon[:3].lower()], int(day), h, int(mi or 0))
            if d < now - D.timedelta(days=1):
                d = d.replace(year=now.year + 1)
        else:
            d = now.replace(hour=h, minute=int(mi or 0), second=0, microsecond=0)
            if d <= now:
                d += D.timedelta(days=1)
    except (KeyError, ValueError):
        return None
    return d.timestamp()


def hours_left(u, key, default_h):
    t = u.get(key + "_reset_ts") or reset_ts(u.get(key + "_reset"), u.get("ts", time.time()))
    if t is None:
        return default_h
    return max(1.0, (t - time.time()) / 3600)


def rank(u, kind, running_n, preferred):
    key = "fable" if kind == "fable" else "week"      # mythos는 따로 한도 칸이 없어 주간 전체 리셋 기준
    return hours_left(u, key, 168.0) + 3 * running_n - (2 if preferred else 0)


def flag_path(acct, kind):
    return os.path.join(STATE, "limit.%s.%s" % (acct, kind))


def flagged(acct, kind):
    for k in ({kind, "all"} if kind in ("fable", "mythos") else {"all"}):
        try:
            if int(open(flag_path(acct, k)).read().split()[0]) > time.time():
                return True
        except (OSError, ValueError, IndexError):
            pass
    return False


def running():
    """계정별로 지금 도는 herdr 일꾼·리뷰어 수(orch.sh가 띄운 claude만 센다. 사용자 대화 세션은 쉬는 동안
    한도를 거의 안 쓰므로 세지 않는다)."""
    n = {}
    try:
        out = subprocess.run(["ps", "eww", "-ax", "-o", "command="], capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.SubprocessError):
        return n
    for line in out.splitlines():
        head = line.split(" ", 1)[0]
        if not head.endswith("/claude") and head != "claude" and "/claude/versions/" not in head:
            continue
        if "unattended Herdr" not in line:
            continue
        acct = "default"
        i = line.find("CLAUDE_CONFIG_DIR=")
        if i >= 0:
            d = line[i + 18:].split(" ", 1)[0].rstrip("/")
            if os.path.realpath(d) != os.path.realpath(os.path.join(HOME, ".claude")):
                acct = os.path.basename(d)
        n[acct] = n.get(acct, 0) + 1
    return n


# Mythos(보안 전용)를 띄워도 되는 계정: 승인된 계정만. orch.sh는 ORCH_MYTHOS=1일 때만 Mythos를 고르러 온다.
# 기기마다 계정 폴더 이름이 다를 수 있어 로그인 메일(ORCH_MYTHOS_EMAILS)로도 정할 수 있다. 둘 다 비우면 풀의 모든 계정을 허용한다.
MYTHOS_EMAILS = set((os.environ.get("ORCH_MYTHOS_EMAILS") or "").split())


def email_of(acct):
    f = os.path.join(HOME, ".claude.json") if acct == "default" else os.path.join(ACCOUNTS_DIR, acct, ".claude.json")
    try:
        return (json.load(open(f, encoding="utf-8")).get("oauthAccount") or {}).get("emailAddress") or ""
    except (OSError, ValueError):
        return ""


def mythos_ok(acct):
    names = (os.environ.get("ORCH_MYTHOS_ACCOUNTS") or "").split()   # 폴더 이름으로 직접 지정하면 그것을 따른다
    if names:
        return acct in names
    return email_of(acct) in MYTHOS_EMAILS if MYTHOS_EMAILS else True


def pick(kind, prefer=""):
    c, run, best = refresh(), running(), None
    for a in accounts():
        if kind == "mythos" and not mythos_ok(a):
            continue
        u = c.get(a) or {}
        if not u.get("ok") or flagged(a, kind):
            continue
        if u.get("session", 100) >= MAX_SESSION or u.get("week", 100) >= MAX_WEEK:
            continue
        if CONDUCTOR and a == CONDUCTOR and (u.get("session", 100) >= CONDUCTOR_MAX or u.get("week", 100) >= CONDUCTOR_WEEK_MAX or run.get(a, 0) >= CONDUCTOR_WORKERS):
            continue
        if kind == "fable" and (u.get("fable_unknown") or u.get("fable", 100) >= MAX_FABLE):
            continue
        tier = 0
        if kind == "other" and RESERVE:
            fable_alive = u.get("fable", 100) < MAX_FABLE and not flagged(a, "fable")
            tier = 0 if not fable_alive else (1 if u.get("week", 100) < RESERVE else 2)
        score = (tier, rank(u, kind, run.get(a, 0), a == prefer))
        if best is None or score < best[0]:
            best = (score, a)
    return best[1] if best else ""


def mark(acct, kind, until):
    os.makedirs(STATE, exist_ok=True)
    until = int(until)
    open(flag_path(acct, kind), "w").write("%d %s\n" % (until, time.strftime("%m-%d %H:%M", time.localtime(until))))
    c = load()                              # 캐시도 바로 가득 찬 것으로(다음 읽기 전까지 다시 고르지 않게)
    if acct in c:
        c[acct]["fable" if kind == "fable" else "session"] = 100
        c[acct]["api_ts"] = 0          # 10분 뒤가 아니라 다음 배치 때 실제 값으로 다시 확인
        save(c)


def _en():
    """출력 언어: ORCH_LANG(orch.sh가 판정해 넘긴다) → 없거나 auto면 LC_ALL·LC_MESSAGES·LANG."""
    v = (os.environ.get("ORCH_LANG") or "auto").strip().lower()
    if v in ("ko", "en"):
        return v == "en"
    loc = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or ""
    return not loc.lower().startswith("ko")


def show():
    # 줄 형식은 taskboard.py pool_rows가 읽는다(한국어·영어 둘 다). 바꾸면 그쪽 정규식도 같이 고친다.
    c, run, en = load(), running(), _en()
    if en:
        print("account pool (as of %s; caps 5h<%d%% week<%d%% Fable<%d%%%s)" % (time.strftime("%m-%d %H:%M"), MAX_SESSION, MAX_WEEK, MAX_FABLE, "; accounts with Fable left give other models up to %d%% of their week" % RESERVE if RESERVE else ""))
    else:
        print("계정 풀(%s 기준 5시간<%d%% 주간<%d%% Fable<%d%%%s)" % (time.strftime("%m-%d %H:%M"), MAX_SESSION, MAX_WEEK, MAX_FABLE, ", Fable 남은 계정은 다른 모델에 주간 %d%%까지" % RESERVE if RESERVE else ""))
    for a in accounts():
        u = c.get(a) or {}
        age = int((time.time() - u.get("ts", 0)) / 60) if u.get("ts") else None
        flags = [k for k in ("fable", "all") if flagged(a, k) and (k == "all" or not flagged(a, "all"))]
        if u.get("ok") and en:
            print("  %-22s 5h %3d%%  week %3d%% (reset in %3.0fh)  Fable %3d%% (reset in %3.0fh)  workers %d  (%s min ago)%s" % (
                a, u["session"], u["week"], hours_left(u, "week", 168), u.get("fable", 0), hours_left(u, "fable", 168),
                run.get(a, 0), age,
                ("  limit on record: " + ",".join(flags)) if flags else ""))
        elif u.get("ok"):
            print("  %-22s 5시간 %3d%%  주간 %3d%%(리셋 %3.0f시간 뒤)  Fable %3d%%(리셋 %3.0f시간 뒤)  도는 일꾼 %d  (%s분 전)%s" % (
                a, u["session"], u["week"], hours_left(u, "week", 168), u.get("fable", 0), hours_left(u, "fable", 168),
                run.get(a, 0), age,
                ("  한도 기록: " + ",".join(flags)) if flags else ""))
        elif en:
            print("  %-22s read failed: %s%s" % (a, u.get("error", "not read yet"), " (%s min ago)" % age if age is not None else ""))
        else:
            print("  %-22s 읽기 실패: %s%s" % (a, u.get("error", "아직 안 읽음"), " (%s분 전)" % age if age is not None else ""))


def main(argv):
    cmd = argv[0] if argv else "show"
    if cmd == "accounts":
        print("\n".join(accounts()))
    elif cmd == "refresh":
        refresh("--force" in argv)
    elif cmd == "pick":
        print(pick(argv[1], argv[2] if len(argv) > 2 else ""))
    elif cmd == "mark":
        mark(argv[1], argv[2], argv[3])
    elif cmd == "flagged":
        sys.exit(0 if flagged(argv[1], argv[2]) else 1)
    elif cmd == "show":
        show()
    else:
        print(__doc__)
        sys.exit(2)


if __name__ == "__main__":
    main(sys.argv[1:])
