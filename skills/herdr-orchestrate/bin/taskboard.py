#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""herdr-orchestrate 과제 현황판 — 프로젝트마다 정적 HTML 한 장(index.html)을 만든다.

orch.sh가 프로젝트 설정(.orch/config.sh)을 읽어 환경변수로 넘긴다(직접 부를 때도 같은 이름을 쓴다):
  ROOT(메인 저장소) · WTROOT(worktree 상위) · BASE(병합 브랜치) · SESSION · BOARD_OUT(출력 폴더, 기본 $ROOT/.orch/board)
  BOARD_SHARE_OUT(있으면 공유용 판도 그 폴더에 만든다 — 과제 번호·정해진 단계 이름·상태·만든 때만) ·
  BOARD_TITLE(제목, 기본 폴더 이름) · ORCH_POOL(1이면 계정 사용량 표) · POOL_PY · BOARD_INTERVAL(새로 고침 초)
자료(있는 것만 쓴다):
  .orch/tasks/<과제>.md 첫 줄 = 제목, "배분: code:3" 줄 = 배분
  .orch/status/<과제>.txt = "때<TAB>단계<TAB>누가" (orch.sh stage가 쓴다 — 지휘자가 적은 단계가 먼저)
  git worktree의 task/<과제> 가지 = 진행 중 · $BASE의 "merge task/<과제>" 커밋 = 합침
  .orch/models.log = 과제별 마지막 모델·계정 · .orch/BACKLOG.md = 대기열(## 묶음 아래 - 줄)
  herdr(HERDR · SESSION) pane list의 agent_status · pane read 화면 + 인계·결과 파일 커밋 시각
    → 과제마다 상태 ▶ 일하는 중 · ✓ 끝남 · ⏸ 기다림 · ⚠ 멈춤 의심(BOARD_FROZEN_MIN, 기본 15분)
색만으로 가르지 않는다: 단계마다 모양(● ◆ ■ ○ ✓)과 글을 같이 쓴다.
"""
import hashlib
import html
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(os.environ.get("ROOT") or ".").resolve()
WTROOT = Path(os.environ.get("WTROOT") or (str(ROOT) + "-wt"))
BASE = os.environ.get("BASE") or "main"
OUT = Path(os.environ.get("BOARD_OUT") or (ROOT / ".orch" / "board"))
SHARE_OUT = os.environ.get("BOARD_SHARE_OUT") or ""
TITLE = os.environ.get("BOARD_TITLE") or ROOT.name
INTERVAL = int(os.environ.get("BOARD_INTERVAL") or 120)
ORCH = ROOT / ".orch"


def _lang():
    """ORCH_LANG(ko|en|auto). orch.sh가 판정한 값을 넘긴다. auto면 LC_ALL → LC_MESSAGES → LANG가 ko로 시작하면 ko."""
    v = (os.environ.get("ORCH_LANG") or "auto").strip().lower()
    if v in ("ko", "en"):
        return v
    loc = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or ""
    return "ko" if loc.lower().startswith("ko") else "en"


LANG = _lang()


def tr(ko, en):
    return en if LANG == "en" else ko


# 단계 → (모양, 칸). 모양과 글로 구분한다(색은 거들 뿐). 한국어·영어 단계 이름을 모두 알아본다(소문자로 견준다).
STAGES = [
    ("수정", "●", "dev"), ("fix", "●", "dev"), ("개발", "●", "dev"), ("develop", "●", "dev"),
    ("테스터", "◆", "check"), ("tester", "◆", "check"),
    ("검증", "■", "check"), ("verif", "■", "check"), ("검토", "■", "check"), ("review", "■", "check"),
    ("대기", "○", "wait"), ("waiting", "○", "wait"),
    ("합침", "✓", "done"), ("merged", "✓", "done"), ("landed", "✓", "done"),
]
WAIT_WORDS = ("대기", "waiting")   # 단계가 이 말로 시작하면 기다림


def stage_head(text):
    """단계 글의 앞머리(' — '·':' 앞). 뒤의 까닭·메모에 든 말이 칸을 바꾸지 않게 앞머리로 먼저 판정한다."""
    return re.split(r"\s+[—–-]\s+|:", text, 1)[0].lower()


def stage_of(text):
    if is_wait(text):   # 대기가 먼저: "waiting — after T2 review", "대기 — T4 review 뒤"는 ○ 대기
        return "○", "wait"
    for t in (stage_head(text), text.lower()):   # "테스터 확인 — T2 fix 뒤"는 ◆ 테스터
        for key, mark, col in STAGES:
            if key in t:
                return mark, col
    return "●", "dev"


def is_wait(stage):
    return stage.lower().startswith(WAIT_WORDS)


def plain_wait(stage):
    """까닭 없이 '대기'·'waiting'만 적힌 단계."""
    return stage.strip().lower() in WAIT_WORDS


def sh(args, cwd=ROOT, timeout=20):
    try:
        return subprocess.run(args, cwd=str(cwd), capture_output=True, text=True,
                              encoding="utf-8", errors="replace", timeout=timeout).stdout
    except Exception:
        return ""


def esc(s):
    return html.escape(str(s))


def natkey(s):
    return [int(p) if p.isdigit() else p.lower() for p in re.split(r"(\d+)", s)]


def read(p):
    try:
        return Path(p).read_text(encoding="utf-8")
    except Exception:
        return ""


def tasks():
    """과제 id → {title, alloc}. 지시서가 없는 진행 과제도 나중에 끼워 넣는다."""
    out = {}
    d = ORCH / "tasks"
    if not d.is_dir():
        return out
    for p in d.glob("*.md"):
        tid = p.stem
        txt = read(p)
        first = next((l for l in txt.splitlines() if l.strip()), "")
        t = re.sub(r"^#+\s*", "", first)
        t = re.sub(r"^((과제|[Tt]ask)\s*)?" + re.escape(tid) + r"\s*[—:\-–]?\s*", "", t)
        m = re.search(r"(?:배분|Allocation)\s*[:：]\s*\**\s*`?([a-z]+:\d[^\s`]*)", txt) or re.search(r"\(((?:code|doc|ppt|research|sec):\d[^)\s]*)[^)]*\)\s*$", t)
        t = re.sub(r"\s*\((code|doc|ppt|research|sec|review):\d[^)]*\)\s*$", "", t).strip()
        out[tid] = {"title": t or tid, "alloc": m.group(1) if m else ""}
    return out


def merged():
    """$BASE에 합친 과제 → 합친 때(가장 처음)."""
    res = {}
    log = sh(["git", "log", BASE, "--first-parent", "--format=%ad\t%s", "--date=format:%m-%d %H:%M"], timeout=30)
    for line in log.splitlines():
        if "\t" not in line:
            continue
        d, s = line.split("\t", 1)
        m = re.match(r"[Mm]erge (?:branch )?'?(?:task/)([^\s'\"]+)", s)
        if m:
            res[m.group(1).rstrip(":")] = d   # 오래된 쪽이 나중에 와서 덮는다 → 처음 합친 때
    return res


def worktrees():
    """진행 중: task/<과제> 가지를 가진 worktree → 경로."""
    res, path = {}, None
    for line in sh(["git", "worktree", "list", "--porcelain"]).splitlines():
        if line.startswith("worktree "):
            path = Path(line[9:])
        elif line.startswith("branch refs/heads/task/") and path is not None:
            res[line[len("branch refs/heads/task/"):]] = path
    return res


def status(tid):
    parts = read(ORCH / "status" / (tid + ".txt")).strip().split("\t")
    if len(parts) >= 2 and parts[1]:
        return {"when": parts[0], "stage": parts[1], "who": parts[2] if len(parts) > 2 else ""}
    return None


def guess_stage(tid, wt):
    """지휘자가 단계를 적지 않았을 때 커밋으로 짐작한다."""
    subj = sh(["git", "log", "-1", "--format=%s", BASE + "..HEAD"], cwd=wt).strip()
    if not subj:
        return tr("개발 중", "developing"), tr("아직 커밋 없음", "no commits yet")
    if re.search(r"^review: " + re.escape(tid) + r"\b", subj):
        return tr("검증자 검토 끝 → 병합 판단", "verifier review done → merge decision"), subj
    if re.search(r"DONE " + re.escape(tid) + r"\b", subj):
        return tr("개발 끝 → 검토 대기", "development done → awaiting review"), subj
    return tr("개발 중", "developing"), subj


def models():
    """과제 → 마지막으로 띄운 모델·계정(.orch/models.log)."""
    res = {}
    for line in read(ORCH / "models.log").splitlines():
        m = re.match(r"(\S+ \S+) (\S+) (\S+) 배분=(\S+) → (\S+) (\S+).*?계정=(\S+)", line)
        if m:
            res[m.group(2)] = "%s %s · %s" % (m.group(5), m.group(6), m.group(7))
    return res


# ── 과제 상태: ▶ 일하는 중 · ✓ 끝남 · ⏸ 기다림 · ⚠ 멈춤 의심 ──
# "멈춘 건지 끝난 건지 다른 과제를 기다리는 건지"를 한눈에. 끝남은 커밋 제목('DONE')이 아니라
# 일꾼 탭이 쉬는지(herdr agent_status)와 인계·결과 파일이 단계를 적은 뒤에 커밋됐는지로 본다.
HERDR = os.environ.get("HERDR") or shutil.which("herdr") or next(
    (c for c in ("/opt/homebrew/bin/herdr", os.path.expanduser("~/.local/bin/herdr"), "/usr/local/bin/herdr") if os.path.exists(c)), "")
SESSION = os.environ.get("SESSION") or ""
FROZEN_MIN = int(os.environ.get("BOARD_FROZEN_MIN") or 15)   # 일하는 중인데 화면이 이만큼 그대로면 멈춤 의심
STATE_FILE = ORCH / "status" / ".board_state.json"           # 탭 화면 지문(멈춤 판정용). status/는 저장소에 안 들어간다
HANDOFF = [".orch/handoff/{t}.md", ".orch/verify/results/{t}.md", ".orch/review/{t}.md"]
LADDER = tr(["개발", "테스터", "검증", "합침"], ["develop", "tester", "verify", "merge"])
STATE_MARK = {"run": "▶", "done": "✓", "wait": "⏸", "stall": "⚠", "unknown": "?"}
STATE_NAME = tr({"run": "일하는 중", "done": "끝남", "wait": "기다림", "stall": "멈춤 의심", "unknown": "알 수 없음"},
                {"run": "Working", "done": "Done", "wait": "Waiting", "stall": "Possibly stuck", "unknown": "Unknown"})


def normpath(p):
    """맥·리눅스·윈도우(Git Bash /c/…, C:\\…) 경로를 견줄 수 있게 맞춘다."""
    s = str(p).replace("\\", "/").rstrip("/")
    m = re.match(r"^/([A-Za-z])/(.*)$", s)
    if m:
        s = m.group(1) + ":/" + m.group(2)
    return s.lower() if re.match(r"^[A-Za-z]:/", s) else s


def herdr(*args, timeout=15):
    if not HERDR or not SESSION:
        return ""
    return sh([HERDR, "--session", SESSION] + list(args), timeout=timeout)


def panes_by_task(W):
    """과제 → 그 worktree 안에 있는 herdr 탭들. herdr를 못 읽으면 None."""
    try:
        panes = json.loads(herdr("pane", "list"))["result"]["panes"]
    except Exception:
        return None
    roots = sorted(((normpath(p), t) for t, p in W.items()), key=lambda x: -len(x[0]))
    out = {}
    for p in panes:
        cwd = normpath(p.get("cwd") or "")
        for root, tid in roots:
            if cwd == root or cwd.startswith(root + "/"):
                out.setdefault(tid, []).append(p)
                break
    return out


def pane_screen(pid):
    """(지금 하는 일 한 줄, 화면 지문). 예: '✽ Osmosing… (Run tests · 12m 3s · ↓ 9k tokens)' → 'Run tests (12m 3s째)'."""
    txt = herdr("pane", "read", pid, "--lines", "40", timeout=10)
    act = ""
    for line in txt.splitlines():
        m = re.match(r"^\s*\S\s+\S+…\s*\((.*)\)\s*$", line)
        if m:
            act = m.group(1)
    keep = [x.strip() for x in act.split(" · ") if x.strip() and not re.match(
        r"^((\d+h\s*)?(\d+m\s*)?\d+s|[↓↑]\s*[\d.,]+k?\s*tokens|thinking.*|esc to.*)$", x.strip())]
    el = re.search(r"\b((?:\d+h\s*)?(?:\d+m\s*)?\d+s)\b", act)
    act = (" · ".join(keep) or (tr("생각 중", "thinking") if act else "")) + (tr(" (%s째)", " (%s)") % el.group(1) if el else "")
    return act, (hashlib.md5(txt.encode("utf-8")).hexdigest() if txt else "")


def role_base(tid, W):
    """verify-law 역할 worktree(T3X 테스터 · T3V 검증자 · T3C 비판자 · T3R 검토) → 본 과제 T3. 아니면 None."""
    m = re.match(r"^(.*\d)([VCXR])$", tid)
    return m.group(1) if m and (m.group(1) in W or (ORCH / "status" / (m.group(1) + ".txt")).exists()) else None


def handoff_time(tid, wt, base=None):
    """인계·결과·검토 파일을 마지막으로 커밋한(커밋 전이면 고친) 때. 없으면 0."""
    paths = [p.format(t=x) for p in HANDOFF for x in ([tid, base] if base else [tid])]
    t = sh(["git", "log", "-1", "--format=%ct", BASE + "..HEAD", "--"] + paths, cwd=wt).strip()
    best = int(t) if t.isdigit() else 0
    for p in paths:
        f = Path(wt) / p
        if f.exists() and sh(["git", "status", "--porcelain", "--", p], cwd=wt).strip():
            best = max(best, int(f.stat().st_mtime))
    return best


def last_commit_time(wt):
    t = sh(["git", "log", "-1", "--format=%ct", BASE + "..HEAD"], cwd=wt).strip()
    return int(t) if t.isdigit() else 0


def ago(t):
    if not t:
        return ""
    m = int((time.time() - t) // 60)
    if m < 60:
        return tr("%d분", "%dm") % m
    if m < 1440:
        return tr("%d시간 %d분", "%dh %dm") % (m // 60, m % 60)
    return tr("%d일", "%dd") % (m // 1440)


def ladder_pos(stage):
    steps = ((0, ("수정", "fix", "개발", "develop")), (1, ("테스터", "tester")),
             (2, ("검증", "검토", "verif", "review")), (3, ("합침", "merged", "landed")))
    for s in (stage_head(stage), stage.lower()):   # 앞머리 먼저: "수정 중 — review 반영"은 0(개발)
        for i, keys in steps:
            if any(k in s for k in keys):
                return i
    return 0


def backlog_waits(tids):
    """BACKLOG 줄에 '…뒤'(영어 'after …')가 있으면 그 줄의 과제는 다른 것을 기다리는 중."""
    out = {}
    for g in backlog():
        for row in g["rows"]:
            if "뒤" not in row and not re.search(r"\bafter\b", row, re.I):
                continue
            for t in tids:
                if re.search(r"(?<![\w-])" + re.escape(t) + r"(?![\w-])", row.split(" — ")[0]):
                    out.setdefault(t, row.split(" — ", 1)[-1][:80])
    return out


def classify(active, W):
    """active = [(tid, stage, detail)] → tid → {state, why, pos, since, last}."""
    P = panes_by_task(W)
    try:
        prev = json.loads(read(STATE_FILE) or "{}")
    except Exception:
        prev = {}
    now, new_state, res = time.time(), {}, {}
    waits = backlog_waits([a[0] for a in active])
    stages = {a[0]: a[1] for a in active}
    roles = {}
    for tid in stages:
        b = role_base(tid, W)
        if b:
            roles.setdefault(b, []).append(tid)
    for tid, stg, _ in active:
        wt = W[tid]
        base = role_base(tid, W)
        sf = ORCH / "status" / (tid + ".txt")
        if not sf.exists() and base:
            sf = ORCH / "status" / (base + ".txt")   # 역할 worktree는 본 과제의 단계를 따른다
        stage_t = sf.stat().st_mtime if sf.exists() else 0
        hand_t, last_t = handoff_time(tid, wt, base), last_commit_time(wt)
        ps = (P or {}).get(tid, [])
        working = [p for p in ps if p.get("agent_status") == "working"]
        blocked = [p for p in ps if p.get("agent_status") == "blocked"]
        role_busy = [x for x in roles.get(tid, []) if any(p.get("agent_status") == "working" for p in (P or {}).get(x, []))]
        bstg = stages.get(base, read(sf).split("\t")[1] if base and len(read(sf).split("\t")) > 1 else "") if base else ""
        wait_txt = stg if is_wait(stg) else bstg if is_wait(bstg) else waits.get(tid, "")
        r = {"pos": ladder_pos(stg), "since": ago(stage_t or last_t), "last": ago(last_t)}
        if working:
            acts, frozen = [], False
            for p in working:
                act, fp = pane_screen(p["pane_id"])
                old = prev.get(p["pane_id"], {})
                first = old.get("t", now) if fp and old.get("fp") == fp else now
                new_state[p["pane_id"]] = {"fp": fp, "t": first}
                frozen = frozen or bool(fp and now - first >= FROZEN_MIN * 60)
                if act:
                    acts.append(act)
            r.update(state="stall", why=tr("일꾼 화면이 %d분 넘게 그대로", "worker screen unchanged for over %d min") % FROZEN_MIN) if frozen else \
                r.update(state="run", why=" / ".join(acts)[:120] or tr("일꾼 작업 중", "worker busy"))
        elif blocked:
            r.update(state="stall", why=tr("일꾼이 허락·입력을 기다림 — 탭을 확인", "worker is waiting for permission or input — check its tab"))
        elif role_busy:
            r.update(state="wait", why=tr("%s 일하는 중 — 테스터·검증 차례", "%s working — tester/verifier's turn") % " · ".join(role_busy))
        elif wait_txt:
            on = sorted(set(re.findall(r"(?<![\w-])[A-Z]+\d+[A-Z]?\b", wait_txt)) - {tid})
            body = re.sub(r"^(대기|waiting)\s*[—:\-–]?\s*", "", wait_txt, flags=re.I).strip() or tr("까닭 안 적힘", "no reason given")
            why = (" · ".join(on) + tr(" 기다림 — ", " pending — ") if on else "") + body
            r.update(state="wait", why=why + (tr(" · 인계 커밋됨(%s 전)", " · handoff committed (%s ago)") % ago(hand_t) if hand_t else ""))
        elif hand_t and hand_t >= stage_t:
            sl = stg.lower()
            what = tr("검토 끝", "review done") if any(k in sl for k in ("검증", "검토", "verif", "review")) else \
                tr("테스터 결과 나옴", "tester result in") if ("테스터" in sl or "tester" in sl) else tr("인계 커밋됨", "handoff committed")
            r.update(state="done", why=tr("%s %s 전 · 지휘자 확인 기다림", "%s %s ago · waiting for the conductor") % (what, ago(hand_t)))
        elif P is None:
            r.update(state="unknown", why=tr("herdr 상태를 못 읽음(서버가 꺼졌거나 다른 기기)", "can't read herdr status (server down or another machine)"))
        elif ps:
            r.update(state="stall", why=tr("일꾼은 쉬는데 인계 커밋이 없음", "worker is idle but no handoff is committed") + (tr(" · 마지막 커밋 %s 전", " · last commit %s ago") % ago(last_t) if last_t else ""))
        else:
            r.update(state="stall", why=tr("일꾼 탭이 없고 인계 커밋도 없음", "no worker tab and no handoff commit"))
        res[tid] = r
    try:
        STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
        STATE_FILE.write_text(json.dumps(new_state), encoding="utf-8")
    except Exception:
        pass
    return res


def badge(s):
    return "<span class='sb %s'>%s %s</span>" % (s, STATE_MARK[s], STATE_NAME[s])


def ladder_html(r):
    if r["state"] == "wait":
        return ""
    pos = r["pos"]
    segs = "".join("<i class='%s'></i>" % ("on" if i <= pos else "") for i in range(len(LADDER)))
    return "<div class='lad' role='img' aria-label='%d/%d %s'>%s</div><div class='ladt'>%d/%d %s</div>" % (
        pos + 1, len(LADDER), LADDER[pos], segs, pos + 1, len(LADDER), LADDER[pos])


def state_summary(S):
    cnt = {}
    for r in S.values():
        cnt[r["state"]] = cnt.get(r["state"], 0) + 1
    order = ["run", "done", "wait", "stall", "unknown"]
    return "<div class='sums'>%s</div>" % "".join(
        "<span class='sb %s'>%s %s <b>%d</b></span>" % (k, STATE_MARK[k], tr("끝남 · 확인 기다림", "Done · awaiting check") if k == "done" else STATE_NAME[k], cnt[k])
        for k in order if cnt.get(k))


def backlog():
    groups, cur = [], None
    for line in read(ORCH / "BACKLOG.md").splitlines():
        if line.startswith("## "):
            cur = {"name": line[3:].strip(), "rows": []}
            groups.append(cur)
        elif cur is not None and re.match(r"^[-*] ", line):
            cur["rows"].append(re.sub(r"\*\*(.+?)\*\*", r"\1", line[2:].strip()))
    return [g for g in groups if g["rows"]]


def pool_rows():
    if os.environ.get("ORCH_POOL") != "1" or not os.environ.get("POOL_PY"):
        return []
    txt = sh([sys.executable, os.environ["POOL_PY"], "show"], timeout=40)
    rows = []
    for line in txt.splitlines()[1:]:
        # pool.py show 줄(한국어·영어 둘 다): "<계정> 5시간 N% 주간 N%(…) Fable N%(…) 도는 일꾼 N" / "<acct> 5h N% week N% (…) Fable N% (…) workers N"
        m = re.match(r"\s*(\S+)\s+(?:5시간|5h)\s+(\d+)%.*?(?:주간|week)\s+(\d+)%.*?Fable\s+(\d+)%.*?(?:도는 일꾼|workers) (\d+)", line)
        if m:
            rows.append(m.groups())
    return rows


def bar(v):
    v = int(v)
    cls = "hi" if v >= 90 else "mid" if v >= 75 else "lo"
    return "<div class='bar'><div class='fill %s' style='width:%d%%'></div><span>%d%%%s</span></div>" % (
        cls, min(v, 100), v, " ⚠" if v >= 90 else "")


CSS = """
:root{--bg:#14161b;--card:#1d2027;--ink:#e8e6e1;--dim:#9aa0a8;--line:#2c3038;--acc:#e0913a;--ok:#7fc8a9;--bad:#e46a5c}
@media (prefers-color-scheme: light){:root{--bg:#f6f4ef;--card:#fff;--ink:#22252b;--dim:#5f656e;--line:#e3dfd6;--acc:#a85a14;--ok:#2d7a5c;--bad:#b33b2e}}
body{margin:0;background:var(--bg);color:var(--ink);font:15px/1.5 -apple-system,"Apple SD Gothic Neo","Noto Sans KR","Malgun Gothic",sans-serif;padding:16px max(14px,env(safe-area-inset-left))}
h1{font-size:21px;margin:0 0 4px} h2{font-size:16px;margin:24px 0 8px;color:var(--acc)} .sub0,.legend{color:var(--dim);font-size:12.5px}
.card{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:10px 12px;overflow-x:auto}
table{border-collapse:collapse;width:100%} td,th{padding:7px 8px;border-bottom:1px solid var(--line);vertical-align:top;text-align:left}
th{color:var(--dim);font-weight:600;font-size:12px} .id{font-family:ui-monospace,Menlo,Consolas,monospace;color:var(--acc);white-space:nowrap}
.d{white-space:nowrap;color:var(--dim);font-size:13px} .det{color:var(--dim);font-size:12.5px} .st{white-space:nowrap;font-weight:600}
.tiles{display:grid;grid-template-columns:repeat(auto-fit,minmax(120px,1fr));gap:10px;margin:14px 0 8px}
.tile{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:10px 12px} .tv{font-size:28px;font-weight:700;line-height:1.1} .tl{font-size:13px}
.prog{height:14px;background:var(--line);border-radius:7px;overflow:hidden;margin-top:6px} .pf{height:100%;background:var(--acc)}
.kanban{display:grid;grid-template-columns:repeat(4,minmax(190px,1fr));gap:10px;overflow-x:auto}
.kcol{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:8px;min-width:190px} .kh{font-weight:700;margin-bottom:6px}
.kc{border:1px solid var(--line);border-radius:7px;padding:6px 8px;margin:6px 0;font-size:13px;line-height:1.35} .kc.wait{border-style:dashed;color:var(--dim)}
.kc.done{border-style:dotted} .cnt{color:var(--dim);font-weight:400;font-size:12px}
.bar{position:relative;background:var(--line);border-radius:6px;height:18px;min-width:90px} .fill{height:100%;border-radius:6px}
.fill.lo{background:var(--ok)} .fill.mid{background:var(--acc)} .fill.hi{background:var(--bad);background-image:repeating-linear-gradient(45deg,transparent 0 4px,rgba(0,0,0,.3) 4px 7px)}
.bar span{position:absolute;left:6px;top:0;font-size:11.5px;line-height:18px}
.fresh{border:2px dashed var(--bad);border-radius:8px;padding:8px 10px;margin:10px 0;font-weight:700} .fresh[hidden]{display:none}
ul{margin:4px 0;padding-left:20px} a{color:var(--acc)}
.sb{display:inline-block;border:1.5px solid var(--line);border-radius:999px;padding:1px 9px;font-size:12.5px;font-weight:700;white-space:nowrap;margin:0 6px 3px 0}
.sb.run{border-color:var(--acc);color:var(--acc)} .sb.done{border:3px double var(--ok);color:var(--ok)}
.sb.wait{color:var(--dim);border-style:dashed} .sb.stall{border-color:var(--bad);color:#fff;background:var(--bad)} .sb.unknown{color:var(--dim)}
.sums{margin:6px 0 10px} .sums b{font-size:14px;margin-left:2px} .kc .sb{font-size:11px;padding:0 6px;margin-right:4px}
.why{font-size:13px;margin:1px 0 3px} .ttl{color:var(--dim);font-size:12.5px}
tr.row.stall td:first-child{box-shadow:inset 4px 0 var(--bad)} tr.row.done td:first-child{box-shadow:inset 4px 0 var(--ok)}
.lad{display:flex;gap:3px;margin-top:5px;max-width:140px} .lad i{flex:1;height:7px;border-radius:2px;border:1px solid var(--dim)} .lad i.on{background:var(--ink);border-color:var(--ink)}
.ladt{font-size:11.5px;color:var(--dim);font-weight:400}
@media (max-width:700px){.kanban{grid-template-columns:1fr}.kcol{min-width:0}.tiles{grid-template-columns:repeat(2,1fr)}
 .card table th:nth-child(4),.card table td:nth-child(4){display:none} body{font-size:14.5px}
 table.act,table.act tbody{display:block;width:100%} table.act tr:first-child,table.act td:nth-child(5){display:none}
 table.act tr.row{display:grid;grid-template-columns:52px minmax(0,1fr);border-bottom:1px solid var(--line)}
 table.act tr.row td{border:0;padding:4px 6px;min-width:0;overflow-wrap:anywhere} table.act td.st{grid-column:2;white-space:normal}}
"""


# 오래된 화면 알림: 만든 때(data-ts)와 보는 기기의 시계를 견줘 나이를 보여 주고, 오래되면 글로 경고한다.
# 새로 고침도 여기서 한다. 먼저 서버에 닿는지 보고 나서 다시 읽으므로, 오프라인 폰에서도 마지막 화면이 오류 쪽으로 바뀌지 않는다.
STALE_SEC = max(INTERVAL * 3, 600)


def freshness_head():
    return "<noscript><meta http-equiv='refresh' content='%d'></noscript>" % INTERVAL


def freshness_bar(ts):
    return "<div id='fresh' class='fresh' role='status' data-ts='%d' hidden></div>" % ts


def freshness_js():
    return """<script>(function(){
var el=document.getElementById('fresh'),ts=+el.getAttribute('data-ts'),stale=%d,every=%d,last=Date.now();
function age(s){var m=Math.floor(s/60);return m<60?m+'%s':m<1440?Math.floor(m/60)+'%s':Math.floor(m/1440)+'%s'}
function show(){var s=Math.max(0,Date.now()/1000-ts);el.hidden=s<stale;el.textContent='%s'.replace('{age}',age(s))}
function refresh(){last=Date.now();
if(location.protocol==='file:'){location.reload();return}
fetch(location.href,{method:'HEAD',cache:'no-store'}).then(function(r){if(r.ok)location.reload()}).catch(function(){})}
show();setInterval(show,15000);setInterval(refresh,every*1000);
document.addEventListener('visibilitychange',function(){if(!document.hidden){show();if(Date.now()-last>every*1000)refresh()}});
})();</script>""" % (STALE_SEC, INTERVAL, tr("분", " min"), tr("시간", " h"), tr("일", " d"),
                     tr("⚠ 오래된 화면 — {age} 전에 만든 판이다. 지금 상태와 다를 수 있다.",
                        "⚠ Old snapshot — generated {age} ago. The current state may differ."))


def write_page(folder, text):
    """folder/index.html을 한 번에 바꿔 쓴다. 저장소 안이면 .gitignore도 둔다(만든 판은 저장소에 넣지 않는다)."""
    folder.mkdir(parents=True, exist_ok=True)
    gi = folder / ".gitignore"
    if str(folder.resolve()).startswith(str(ROOT) + os.sep) and not gi.exists():
        gi.write_text("*\n", encoding="utf-8")
    tmp = folder / "index.html.tmp"
    tmp.write_text(text, encoding="utf-8")
    os.replace(str(tmp), str(folder / "index.html"))


def public_stage(text):
    """공유용 단계 이름. 사람이 적은 글(까닭·메모)은 버리고 정해진 이름만 낸다."""
    mark, col = stage_of(text)
    name = {"●": tr("개발 · 수정", "developing · fixing"), "◆": tr("테스터 확인", "tester check"),
            "■": tr("검토", "review"), "○": tr("대기", "waiting"), "✓": tr("합침", "merged")}[mark]
    return "%s %s" % (mark, name)


def share_page(active, S, waiting, n_done, ts):
    """공유용 판. 넣어도 되는 것만 골라 새로 쓴다: 과제 번호 · 단계(정해진 이름) · 상태 · 개수 · 만든 때.
    제목·프로젝트 이름·까닭·지금 하는 일·모델·계정·배분·대기열·가지 이름은 넣지 않는다."""
    rows = "".join("<tr><td class='id'>%s</td><td>%s</td><td>%s</td></tr>" % (esc(t), badge(S[t]["state"]), public_stage(s))
                   for t, s, _ in active)
    rows += "".join("<tr><td class='id'>%s</td><td>%s</td><td>%s</td></tr>" % (esc(t), tr("시작 전", "not started"), "○ " + tr("대기", "waiting"))
                    for t, _ in waiting)
    return "\n".join([
        "<!doctype html><html lang='%s'><head><meta charset='utf-8'>" % LANG,
        "<meta name='viewport' content='width=device-width, initial-scale=1'><meta name='robots' content='noindex'>" + freshness_head(),
        "<title>%s</title><style>%s</style></head><body>" % (tr("과제 상태", "Task status"), CSS),
        "<h1>%s</h1>" % tr("과제 상태", "Task status"),
        "<div class='sub0'>%s %s</div>" % (tr("만든 때", "generated"), time.strftime("%Y-%m-%d %H:%M %z", time.localtime(ts))),
        freshness_bar(ts),
        "<p>%s</p>" % (tr("합침 %d · 진행 중 %d · 시작 전 %d", "merged %d · in progress %d · not started %d") % (n_done, len(active), len(waiting))),
        state_summary(S),
        "<div class='card'><table><tr>%s</tr>%s</table></div>" % (
            "".join("<th>%s</th>" % h for h in tr(["과제", "상태", "단계"], ["Task", "Status", "Stage"])),
            rows or "<tr><td colspan=3>%s</td></tr>" % tr("없음", "none")),
        freshness_js(), "</body></html>"])


def build():
    T = tasks()
    M = merged()
    W = worktrees()
    MO = models()
    for tid in list(W) + list(M):
        T.setdefault(tid, {"title": tr("(지시서 없음)", "(no brief)"), "alloc": ""})

    active, waiting, done = [], [], []
    for tid in sorted(T, key=natkey):
        st = status(tid)
        if tid in M and tid not in W:
            done.append(tid)
            continue
        if tid in W:
            if st:
                stage, detail = st["stage"], ((st["who"] + " · ") if st["who"] else "") + tr("단계 적음 ", "stage set ") + st["when"]
            else:
                stage, detail = guess_stage(tid, W[tid])
            if not st or not st["who"]:
                detail = (MO.get(tid, "") + " · " if MO.get(tid) else "") + detail
            active.append((tid, stage, detail))
        else:
            waiting.append((tid, st["stage"] if st else tr("대기", "waiting")))

    ts = int(time.time())
    now = time.strftime("%Y-%m-%d %H:%M", time.localtime(ts))
    n_done, n_act, n_wait = len(done), len(active), len(waiting)
    denom = n_done + n_act + n_wait
    pct = int(round(100.0 * n_done / denom)) if denom else 0
    tiles = [(tr("완료", "Done"), n_done, tr("%s에 합침", "merged into %s") % BASE), (tr("진행 중", "In progress"), n_act, tr("개발 · 검토", "develop · review")),
             (tr("대기", "Waiting"), n_wait, tr("지시서만 있음", "brief only")), (tr("진척", "Progress"), "%d%%" % pct, "")]
    th = "".join("<div class='tile'><div class='tv'>%s</div><div class='tl'>%s</div><div class='legend'>%s</div></div>" % (v, esc(l), esc(s)) for l, v, s in tiles)

    def card(tid, cls="", extra=""):
        return "<div class='kc %s'><span class='id'>%s</span> %s%s</div>" % (cls, esc(tid), esc(T[tid]["title"][:70]), extra)

    recent = sorted(done, key=lambda t: (M.get(t, ""), natkey(t)), reverse=True)
    cols = {"wait": [], "dev": [], "check": [], "done": []}
    for tid, stg in waiting:
        cols["wait"].append(card(tid, "wait", " <span class='cnt'>○ %s</span>" % esc(stg) if not plain_wait(stg) else ""))
    S = classify(active, W)
    for tid, stg, _ in active:
        mark, col = stage_of(stg)
        cols["check" if col == "check" else "dev"].append(
            "<div class='kc'>%s<span class='id'>%s</span> %s <span class='cnt'>%s %s</span></div>" % (
                badge(S[tid]["state"]), esc(tid), esc(T[tid]["title"][:70]), mark, esc(stg)))
    for tid in recent[:10]:
        cols["done"].append(card(tid, "done", " <span class='cnt'>✓ %s</span>" % esc(M.get(tid, ""))))
    heads = [(tr("○ 대기", "○ Waiting"), "wait", n_wait), (tr("● 개발 · 수정", "● Developing · fixing"), "dev", None),
             (tr("◆■ 테스트 · 검토", "◆■ Testing · review"), "check", None), (tr("✓ 최근 합침", "✓ Recently merged"), "done", n_done)]
    kb = "".join("<div class='kcol'><div class='kh'>%s <span class='cnt'>%d</span></div>%s</div>" % (
        h, c if c is not None else len(cols[k]), "".join(cols[k]) or "<div class='legend'>%s</div>" % tr("없음", "none")) for h, k, c in heads)

    sorder = {"stall": 0, "done": 1, "run": 2, "wait": 3, "unknown": 4}
    act_rows = "".join(
        ("<tr class='row %s'><td class='id'>%s</td><td>%s<div class='why'>%s</div><div class='ttl'>%s</div></td>"
        "<td class='st'>%s %s%s<div class='det'>" + tr("이 단계 %s째%s", "%s in this stage%s") + "</div></td><td class='d'>%s</td><td class='det'>%s</td></tr>") % (
            S[t]["state"], esc(t), badge(S[t]["state"]), esc(S[t]["why"]), esc(T[t]["title"]),
            stage_of(s)[0], esc(s), ladder_html(S[t]), esc(S[t]["since"] or "-"),
            (tr(" · 마지막 커밋 %s 전", " · last commit %s ago") % esc(S[t]["last"])) if S[t]["last"] else "", esc(T[t]["alloc"]), esc(d[:110]))
        for t, s, d in sorted(active, key=lambda a: (sorder.get(S[a[0]]["state"], 4), {"dev": 0, "check": 1}.get(stage_of(a[1])[1], 2), natkey(a[0]))))
    done_rows = "".join("<tr><td class='id'>%s</td><td>%s</td><td class='d'>%s</td></tr>" % (esc(t), esc(T[t]["title"]), esc(M.get(t, ""))) for t in recent[:30])
    wait_rows = "".join("<li><span class='id'>%s</span> %s%s</li>" % (esc(t), esc(T[t]["title"]), "" if plain_wait(s) else " — " + esc(s)) for t, s in waiting)

    blk = ""
    for g in backlog():
        blk += "<h3>%s <span class='cnt'>%d</span></h3><ul>%s</ul>" % (esc(g["name"]), len(g["rows"]), "".join("<li>%s</li>" % esc(r) for r in g["rows"]))
    pool = "".join("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td><td class='d'>%s</td></tr>" % (esc(a), bar(s5), bar(wk), bar(fb), w) for a, s5, wk, fb, w in pool_rows())

    out = ["<!doctype html><html lang='%s'><head><meta charset='utf-8'>" % LANG,
           "<meta name='viewport' content='width=device-width, initial-scale=1'>" + freshness_head(),
           tr("<title>%s 과제 현황</title>", "<title>%s task board</title>") % esc(TITLE) + "<style>%s</style></head><body>" % CSS,
           tr("<h1>%s — 과제 현황</h1>", "<h1>%s — task board</h1>") % esc(TITLE),
           tr("<div class='sub0'>갱신 %s · %d초마다 새로 고침 · 병합 브랜치 %s</div>",
              "<div class='sub0'>updated %s · refreshes every %ds · merge branch %s</div>") % (now, INTERVAL, esc(BASE)),
           freshness_bar(ts),
           "<div class='tiles'>%s</div>" % th,
           tr("<div class='prog' role='img' aria-label='진척 %d%%'>", "<div class='prog' role='img' aria-label='progress %d%%'>") % pct
           + "<div class='pf' style='width:%d%%'></div></div>" % pct,
           tr("<div class='legend'>진척 %d%% = 완료 %d ÷ (완료 + 진행 중 %d + 대기 %d)</div>",
              "<div class='legend'>progress %d%% = done %d ÷ (done + in progress %d + waiting %d)</div>") % (pct, n_done, n_act, n_wait),
           tr("<h2>한눈에</h2>", "<h2>At a glance</h2>") + "%s<div class='kanban'>%s</div>" % (state_summary(S), kb),
           tr("<h2>진행 중 자세히 (%d)</h2>", "<h2>In progress, in detail (%d)</h2>") % n_act
           + "%s<div class='card'><table class='act'><tr>%s</tr>%s</table>" % (
               state_summary(S), "".join("<th>%s</th>" % h for h in tr(["과제", "상태 · 내용", "단계", "배분", "누가 · 마지막 기록"],
                                                                      ["Task", "Status · details", "Stage", "Allocation", "Who · last record"])),
               act_rows or "<tr><td colspan=5>%s</td></tr>" % tr("없음", "none")),
           tr("<div class='legend'>상태: ▶ 일하는 중(일꾼 탭이 바쁨) · ✓ 끝남(일꾼이 쉬고 인계·결과 파일이 커밋됨 — 지휘자 확인 기다림) · "
              "⏸ 기다림(단계가 '대기 — 까닭'이거나 BACKLOG에 '…뒤') · ⚠ 멈춤 의심(일꾼이 쉬는데 인계 없음, 허락 대기, 화면 %d분째 그대로). "
              "막대 = 개발 → 테스터 → 검증 → 합침 중 지금 칸.</div>",
              "<div class='legend'>Status: ▶ Working (a worker tab is busy) · ✓ Done (the worker is idle and a handoff/result file is committed — waiting for the conductor) · "
              "⏸ Waiting (the stage is 'waiting — reason', or the BACKLOG line says 'after …') · ⚠ Possibly stuck (worker idle with no handoff, waiting for permission, or the same screen for %d min). "
              "Bar = current step of develop → tester → verify → merge.</div>") % FROZEN_MIN,
           tr("<div class='legend'>● 개발 · 수정 &nbsp; ◆ 테스터 &nbsp; ■ 검증자 · 리뷰어 &nbsp; ○ 대기 &nbsp; ✓ 합침 — 순서: 개발 → (테스트 · 검토) → 불합격이면 수정 → 합침</div></div>",
              "<div class='legend'>● developing · fixing &nbsp; ◆ tester &nbsp; ■ verifier · reviewer &nbsp; ○ waiting &nbsp; ✓ merged — order: develop → (test · review) → fix if it fails → merge</div></div>")]
    if wait_rows:
        out.append(tr("<h2>지시서만 있고 아직 안 한 과제 (%d)</h2>", "<h2>Briefed but not started (%d)</h2>") % n_wait + "<div class='card'><ul>%s</ul></div>" % wait_rows)
    out.append(tr("<h2>최근 합친 과제</h2>", "<h2>Recently merged</h2>") + "<div class='card'><table><tr>%s</tr>%s</table></div>" % (
        "".join("<th>%s</th>" % h for h in tr(["과제", "내용", "합친 때"], ["Task", "Title", "Merged"])),
        done_rows or "<tr><td colspan=3>%s</td></tr>" % tr("아직 없음", "none yet")))
    if blk:
        out.append(tr("<h2>대기열 (BACKLOG)</h2>", "<h2>Queue (BACKLOG)</h2>") + "<div class='card'>%s</div>" % blk)
    if pool:
        out.append(tr("<h2>계정 사용량</h2>", "<h2>Account usage</h2>") + "<div class='card'><table><tr>%s</tr>%s</table><div class='legend'>%s</div></div>" % (
            "".join("<th>%s</th>" % h for h in tr(["계정", "5시간", "주간", "Fable", "일꾼"], ["Account", "5-hour", "Weekly", "Fable", "Workers"])),
            pool, tr("빗금 · ⚠ = 90% 넘음", "hatched · ⚠ = over 90%")))
    out.append(freshness_js() + "</body></html>")

    write_page(OUT, "\n".join(out))
    if SHARE_OUT:
        write_page(Path(SHARE_OUT), share_page(active, S, waiting, n_done, ts))
    return OUT / "index.html", n_done, n_act, n_wait


if __name__ == "__main__":
    p, a, b, c = build()
    print(tr("현황판: %s (완료 %d · 진행 %d · 대기 %d)", "task board: %s (done %d · in progress %d · waiting %d)") % (p, a, b, c))
