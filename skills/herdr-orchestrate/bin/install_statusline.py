#!/usr/bin/env python3
"""이 기기의 모든 Claude 계정 설정에 상태줄(statusline.py)을 등록한다(선택 기능, install.sh는 부르지 않는다).
대상: ~/.claude/settings.json과 $ORCH_ACCOUNTS_DIR/*/settings.json(기본 ~/.claude-accounts)(같은 파일을 가리키는 링크는 한 번만).
기존 statusLine은 ~/.claude/orch-state/statusline-prev.json에 백업한다. 다른 설정 키는 건드리지 않는다.
  python3 install_statusline.py [--dry-run]
"""
import json
import os
import re
import sys
import time

HOME = os.path.expanduser("~")
HERE = os.path.dirname(os.path.abspath(__file__))
SL = os.path.join(HERE, "statusline.py")
# 플러그인으로 깔렸으면 HERE가 버전 폴더(…/plugins/cache/…/<버전>/…)라 업데이트 뒤 옛 폴더가 지워지면 상태줄이 깨진다
# → 상태줄에 필요한 파일만 안정된 곳(~/.claude/orch-state/statusline/)에 복사해 그 경로를 등록한다. 다시 돌리면 새 버전으로 덮는다.
if "/plugins/cache/" in HERE.replace(os.sep, "/") and "--dry-run" not in sys.argv:
    import shutil
    _stable = os.path.join(HOME, ".claude", "orch-state", "statusline")
    os.makedirs(_stable, exist_ok=True)
    for _f in ("statusline.py", "usage_api.py"):
        shutil.copy2(os.path.join(HERE, _f), os.path.join(_stable, _f))
    SL = os.path.join(_stable, "statusline.py")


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


def cmd():
    py, sl = sys.executable, SL
    if sys.platform == "darwin" and os.path.exists("/usr/bin/python3"):
        py = "/usr/bin/python3"          # Xcode 경로는 업데이트 때 바뀔 수 있다
    if os.name == "nt":
        py, sl = py.replace("\\", "/"), sl.replace("\\", "/")
    return '"%s" "%s"' % (py, sl)


def targets():
    out, seen = [], set()
    cands = [os.path.join(HOME, ".claude", "settings.json")]
    base = os.environ.get("ORCH_ACCOUNTS_DIR") or os.path.join(HOME, ".claude-accounts")
    if os.path.isdir(base):
        cands += [os.path.join(base, n, "settings.json") for n in sorted(os.listdir(base))]
    for f in cands:
        try:
            real = os.path.realpath(f)
        except OSError:
            real = f
        if real in seen:
            continue
        if os.path.exists(f) or f == cands[0]:
            seen.add(real)
            out.append(f)
    return out


def main(dry):
    want = {"type": "command", "command": cmd(), "padding": 0}
    prev_f = os.path.join(HOME, ".claude", "orch-state", "statusline-prev.json")
    os.makedirs(os.path.dirname(prev_f), exist_ok=True)
    try:
        prev = json.load(open(prev_f, encoding="utf-8"))
    except (OSError, ValueError):
        prev = {}
    for f in targets():
        try:
            d = json.load(open(f, encoding="utf-8")) if os.path.exists(f) else {}
        except (OSError, ValueError) as e:
            print("skipped (read failed):" if EN else "건너뜀(읽기 실패):", f, e)
            continue
        old = d.get("statusLine")
        if old == want:
            print("already set:" if EN else "이미 등록:", f)
            continue
        if old and "statusline.py" not in json.dumps(old):
            prev[f] = {"statusLine": old, "saved": time.strftime("%Y-%m-%d %H:%M")}
        d["statusLine"] = want
        print(("(dry) " if dry else "") + ("set:" if EN else "등록:"), f, "| previous:" if EN else "| 이전:", json.dumps(old, ensure_ascii=False))
        if not dry:
            tmp = f + ".orch-tmp"
            with open(tmp, "w", encoding="utf-8") as fh:
                json.dump(d, fh, ensure_ascii=False, indent=2)
            os.replace(tmp, os.path.realpath(f) if os.path.islink(f) else f)
    if not dry and prev:
        json.dump(prev, open(prev_f, "w", encoding="utf-8"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main("--dry-run" in sys.argv)
