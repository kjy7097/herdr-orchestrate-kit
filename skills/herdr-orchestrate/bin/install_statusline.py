#!/usr/bin/env python3
"""이 기기의 모든 Claude 계정 설정에 상태줄(statusline.py)을 등록한다(선택 기능, install.sh는 부르지 않는다).
대상: ~/.claude/settings.json과 $ORCH_ACCOUNTS_DIR/*/settings.json(기본 ~/.claude-accounts)(같은 파일을 가리키는 링크는 한 번만).
기존 statusLine은 ~/.claude/orch-state/statusline-prev.json에 백업한다. 다른 설정 키는 건드리지 않는다.
  python3 install_statusline.py [--dry-run]
"""
import json
import os
import sys
import time

HOME = os.path.expanduser("~")
HERE = os.path.dirname(os.path.abspath(__file__))
SL = os.path.join(HERE, "statusline.py")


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
            print("건너뜀(읽기 실패):", f, e)
            continue
        old = d.get("statusLine")
        if old == want:
            print("이미 등록:", f)
            continue
        if old and "statusline.py" not in json.dumps(old):
            prev[f] = {"statusLine": old, "saved": time.strftime("%Y-%m-%d %H:%M")}
        d["statusLine"] = want
        print(("(dry) " if dry else "") + "등록:", f, "| 이전:", json.dumps(old, ensure_ascii=False))
        if not dry:
            tmp = f + ".orch-tmp"
            with open(tmp, "w", encoding="utf-8") as fh:
                json.dump(d, fh, ensure_ascii=False, indent=2)
            os.replace(tmp, os.path.realpath(f) if os.path.islink(f) else f)
    if not dry and prev:
        json.dump(prev, open(prev_f, "w", encoding="utf-8"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main("--dry-run" in sys.argv)
