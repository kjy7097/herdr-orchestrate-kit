#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""herdr-orchestrate 과제 현황판 — 프로젝트마다 정적 HTML 한 장(index.html)을 만든다.

orch.sh가 프로젝트 설정(.orch/config.sh)을 읽어 환경변수로 넘긴다(직접 부를 때도 같은 이름을 쓴다):
  ROOT(메인 저장소) · WTROOT(worktree 상위) · BASE(병합 브랜치) · SESSION · BOARD_OUT(출력 폴더, 기본 $ROOT/.orch/board)
  BOARD_TITLE(제목, 기본 폴더 이름) · ORCH_POOL(1이면 계정 사용량 표) · POOL_PY · BOARD_INTERVAL(새로 고침 초)
자료(있는 것만 쓴다):
  .orch/tasks/<과제>.md 첫 줄 = 제목, "배분: code:3" 줄 = 배분
  .orch/status/<과제>.txt = "때<TAB>단계<TAB>누가" (orch.sh stage가 쓴다 — 지휘자가 적은 단계가 먼저)
  git worktree의 task/<과제> 가지 = 진행 중 · $BASE의 "merge task/<과제>" 커밋 = 합침
  .orch/models.log = 과제별 마지막 모델·계정 · .orch/BACKLOG.md = 대기열(## 묶음 아래 - 줄)
색만으로 가르지 않는다: 단계마다 모양(● ◆ ■ ○ ✓)과 글을 같이 쓴다.
"""
import html
import os
import re
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(os.environ.get("ROOT") or ".").resolve()
WTROOT = Path(os.environ.get("WTROOT") or (str(ROOT) + "-wt"))
BASE = os.environ.get("BASE") or "main"
OUT = Path(os.environ.get("BOARD_OUT") or (ROOT / ".orch" / "board"))
TITLE = os.environ.get("BOARD_TITLE") or ROOT.name
INTERVAL = int(os.environ.get("BOARD_INTERVAL") or 120)
ORCH = ROOT / ".orch"

# 단계 → (모양, 칸). 모양과 글로 구분한다(색은 거들 뿐).
STAGES = [
    ("수정", "●", "dev"), ("개발", "●", "dev"),
    ("테스터", "◆", "check"), ("검증", "■", "check"), ("검토", "■", "check"),
    ("대기", "○", "wait"), ("합침", "✓", "done"),
]


def stage_of(text):
    for key, mark, col in STAGES:
        if key in text:
            return mark, col
    return "●", "dev"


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
        t = re.sub(r"^(과제\s*)?" + re.escape(tid) + r"\s*[—:\-–]?\s*", "", t)
        m = re.search(r"배분\s*[:：]\s*([a-z]+:\d[^\s]*)", txt) or re.search(r"\(((?:code|doc|ppt|research|sec):\d[^)\s]*)[^)]*\)\s*$", t)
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
        return "개발 중", "아직 커밋 없음"
    if re.search(r"^review: " + re.escape(tid) + r"\b", subj):
        return "검증자 검토 끝 → 병합 판단", subj
    if re.search(r"DONE " + re.escape(tid) + r"\b", subj):
        return "개발 끝 → 검토 대기", subj
    return "개발 중", subj


def models():
    """과제 → 마지막으로 띄운 모델·계정(.orch/models.log)."""
    res = {}
    for line in read(ORCH / "models.log").splitlines():
        m = re.match(r"(\S+ \S+) (\S+) (\S+) 배분=(\S+) → (\S+) (\S+).*?계정=(\S+)", line)
        if m:
            res[m.group(2)] = "%s %s · %s" % (m.group(5), m.group(6), m.group(7))
    return res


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
        m = re.match(r"\s*(\S+)\s+5시간\s+(\d+)%.*?주간\s+(\d+)%.*?Fable\s+(\d+)%.*?도는 일꾼 (\d+)", line)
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
ul{margin:4px 0;padding-left:20px} a{color:var(--acc)}
@media (max-width:700px){.kanban{grid-template-columns:1fr}.kcol{min-width:0}.tiles{grid-template-columns:repeat(2,1fr)}
 .card table th:nth-child(4),.card table td:nth-child(4){display:none} body{font-size:14.5px}}
"""


def build():
    T = tasks()
    M = merged()
    W = worktrees()
    MO = models()
    for tid in list(W) + list(M):
        T.setdefault(tid, {"title": "(지시서 없음)", "alloc": ""})

    active, waiting, done = [], [], []
    for tid in sorted(T, key=natkey):
        st = status(tid)
        if tid in M and tid not in W:
            done.append(tid)
            continue
        if tid in W:
            if st:
                stage, detail = st["stage"], ((st["who"] + " · ") if st["who"] else "") + "단계 적음 " + st["when"]
            else:
                stage, detail = guess_stage(tid, W[tid])
            if not st or not st["who"]:
                detail = (MO.get(tid, "") + " · " if MO.get(tid) else "") + detail
            active.append((tid, stage, detail))
        else:
            waiting.append((tid, st["stage"] if st else "대기"))

    now = time.strftime("%Y-%m-%d %H:%M")
    n_done, n_act, n_wait = len(done), len(active), len(waiting)
    denom = n_done + n_act + n_wait
    pct = int(round(100.0 * n_done / denom)) if denom else 0
    tiles = [("완료", n_done, "%s에 합침" % BASE), ("진행 중", n_act, "개발 · 검토"), ("대기", n_wait, "지시서만 있음"), ("진척", "%d%%" % pct, "")]
    th = "".join("<div class='tile'><div class='tv'>%s</div><div class='tl'>%s</div><div class='legend'>%s</div></div>" % (v, esc(l), esc(s)) for l, v, s in tiles)

    def card(tid, cls="", extra=""):
        return "<div class='kc %s'><span class='id'>%s</span> %s%s</div>" % (cls, esc(tid), esc(T[tid]["title"][:70]), extra)

    recent = sorted(done, key=lambda t: (M.get(t, ""), natkey(t)), reverse=True)
    cols = {"wait": [], "dev": [], "check": [], "done": []}
    for tid, stg in waiting:
        cols["wait"].append(card(tid, "wait", " <span class='cnt'>○ %s</span>" % esc(stg) if stg != "대기" else ""))
    for tid, stg, _ in active:
        mark, col = stage_of(stg)
        cols["check" if col == "check" else "dev"].append(card(tid, "", " <span class='cnt'>%s %s</span>" % (mark, esc(stg))))
    for tid in recent[:10]:
        cols["done"].append(card(tid, "done", " <span class='cnt'>✓ %s</span>" % esc(M.get(tid, ""))))
    heads = [("○ 대기", "wait", n_wait), ("● 개발 · 수정", "dev", None), ("◆■ 테스트 · 검토", "check", None), ("✓ 최근 합침", "done", n_done)]
    kb = "".join("<div class='kcol'><div class='kh'>%s <span class='cnt'>%d</span></div>%s</div>" % (
        h, c if c is not None else len(cols[k]), "".join(cols[k]) or "<div class='legend'>없음</div>") for h, k, c in heads)

    act_rows = "".join(
        "<tr><td class='id'>%s</td><td>%s</td><td class='st'>%s %s</td><td class='d'>%s</td><td class='det'>%s</td></tr>" % (
            esc(t), esc(T[t]["title"]), stage_of(s)[0], esc(s), esc(T[t]["alloc"]), esc(d[:110]))
        for t, s, d in sorted(active, key=lambda a: ({"dev": 0, "check": 1}.get(stage_of(a[1])[1], 2), natkey(a[0]))))
    done_rows = "".join("<tr><td class='id'>%s</td><td>%s</td><td class='d'>%s</td></tr>" % (esc(t), esc(T[t]["title"]), esc(M.get(t, ""))) for t in recent[:30])
    wait_rows = "".join("<li><span class='id'>%s</span> %s%s</li>" % (esc(t), esc(T[t]["title"]), "" if s == "대기" else " — " + esc(s)) for t, s in waiting)

    blk = ""
    for g in backlog():
        blk += "<h3>%s <span class='cnt'>%d</span></h3><ul>%s</ul>" % (esc(g["name"]), len(g["rows"]), "".join("<li>%s</li>" % esc(r) for r in g["rows"]))
    pool = "".join("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td><td class='d'>%s</td></tr>" % (esc(a), bar(s5), bar(wk), bar(fb), w) for a, s5, wk, fb, w in pool_rows())

    out = ["<!doctype html><html lang='ko'><head><meta charset='utf-8'>",
           "<meta name='viewport' content='width=device-width, initial-scale=1'><meta http-equiv='refresh' content='%d'>" % INTERVAL,
           "<title>%s 과제 현황</title><style>%s</style></head><body>" % (esc(TITLE), CSS),
           "<h1>%s — 과제 현황</h1>" % esc(TITLE),
           "<div class='sub0'>갱신 %s · %d초마다 새로 고침 · 병합 브랜치 %s</div>" % (now, INTERVAL, esc(BASE)),
           "<div class='tiles'>%s</div>" % th,
           "<div class='prog' role='img' aria-label='진척 %d%%'><div class='pf' style='width:%d%%'></div></div>" % (pct, pct),
           "<div class='legend'>진척 %d%% = 완료 %d ÷ (완료 + 진행 중 %d + 대기 %d)</div>" % (pct, n_done, n_act, n_wait),
           "<h2>한눈에</h2><div class='kanban'>%s</div>" % kb,
           "<h2>진행 중 자세히 (%d)</h2><div class='card'><table><tr><th>과제</th><th>내용</th><th>단계</th><th>배분</th><th>누가 · 마지막 기록</th></tr>%s</table>" % (
               n_act, act_rows or "<tr><td colspan=5>없음</td></tr>"),
           "<div class='legend'>● 개발 · 수정 &nbsp; ◆ 테스터 &nbsp; ■ 검증자 · 리뷰어 &nbsp; ○ 대기 &nbsp; ✓ 합침 — 순서: 개발 → (테스트 · 검토) → 불합격이면 수정 → 합침</div></div>"]
    if wait_rows:
        out.append("<h2>지시서만 있고 아직 안 한 과제 (%d)</h2><div class='card'><ul>%s</ul></div>" % (n_wait, wait_rows))
    out.append("<h2>최근 합친 과제</h2><div class='card'><table><tr><th>과제</th><th>내용</th><th>합친 때</th></tr>%s</table></div>" % (done_rows or "<tr><td colspan=3>아직 없음</td></tr>"))
    if blk:
        out.append("<h2>대기열 (BACKLOG)</h2><div class='card'>%s</div>" % blk)
    if pool:
        out.append("<h2>계정 사용량</h2><div class='card'><table><tr><th>계정</th><th>5시간</th><th>주간</th><th>Fable</th><th>일꾼</th></tr>%s</table><div class='legend'>빗금 · ⚠ = 90%% 넘음</div></div>" % pool)
    out.append("</body></html>")

    OUT.mkdir(parents=True, exist_ok=True)
    gi = OUT / ".gitignore"
    if OUT.is_relative_to(ROOT) if hasattr(OUT, "is_relative_to") else str(OUT).startswith(str(ROOT)):
        if not gi.exists():
            gi.write_text("*\n", encoding="utf-8")   # 만든 판은 저장소에 넣지 않는다
    tmp = OUT / "index.html.tmp"
    tmp.write_text("\n".join(out), encoding="utf-8")
    os.replace(str(tmp), str(OUT / "index.html"))
    return OUT / "index.html", n_done, n_act, n_wait


if __name__ == "__main__":
    p, a, b, c = build()
    print("현황판: %s (완료 %d · 진행 %d · 대기 %d)" % (p, a, b, c))
