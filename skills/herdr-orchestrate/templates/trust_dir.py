"""Claude 폴더 신뢰를 미리 등록한다(일꾼 worktree에서 "trust this folder" 확인창이 뜨지 않게). 이 기기의 모든 계정에 적용.

사용: python3 trust_dir.py <폴더> [<폴더> ...]
대상: 이 기기의 모든 Claude 설정 — ~/.claude.json, $CLAUDE_CONFIG_DIR/.claude.json, $ORCH_ACCOUNTS_DIR/*/.claude.json(기본 ~/.claude-accounts).
상위 폴더(예: ~/<proj>-wt)를 신뢰하면 그 아래 새 worktree도 확인창 없이 시작된다.
"""
import glob
import json
import os
import sys
import tempfile


def configs():
    out = [os.path.expanduser("~/.claude.json")]
    if os.environ.get("CLAUDE_CONFIG_DIR"):
        out.append(os.path.join(os.environ["CLAUDE_CONFIG_DIR"], ".claude.json"))
    acc = os.environ.get("ORCH_ACCOUNTS_DIR") or os.path.expanduser("~/.claude-accounts")
    out += glob.glob(os.path.join(acc, "*", ".claude.json"))
    seen, res = set(), []
    for c in out:
        c = os.path.abspath(c)
        if c not in seen and os.path.isfile(c):
            seen.add(c)
            res.append(c)
    return res


def main(paths):
    paths = [os.path.abspath(os.path.expanduser(p)) for p in paths]
    for cfg in configs():
        with open(cfg, encoding="utf-8") as f:
            d = json.load(f)
        projects = d.setdefault("projects", {})
        added = 0
        for p in paths:
            for key in {p, p.replace("\\", "/")}:
                e = projects.setdefault(key, {})
                if not e.get("hasTrustDialogAccepted"):
                    e["hasTrustDialogAccepted"] = True
                    added += 1
        if not added:
            continue
        fd, tmp = tempfile.mkstemp(dir=os.path.dirname(cfg))
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(d, f, indent=2)
        try:
            os.chmod(tmp, os.stat(cfg).st_mode)
        except OSError:
            pass
        os.replace(tmp, cfg)
        en = (os.environ.get("ORCH_LANG") or "").lower() == "en" or (
            (os.environ.get("ORCH_LANG") or "auto").lower() not in ("ko", "en")
            and not (os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "").lower().startswith("ko"))
        print(("%s: trusted +%d" if en else "%s: 신뢰 +%d") % (cfg, added))


if __name__ == "__main__":
    main(sys.argv[1:])
