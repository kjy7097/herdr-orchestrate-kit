#!/usr/bin/env python3
"""계정별 Claude 사용 한도를 읽는다(herdr-orchestrate 계정 풀, 사용량 API가 안 될 때의 대안).

각 계정으로 claude를 가상 터미널에서 띄우고 /usage 화면을 읽어 5시간(session)·주간 전체(week)·
주간 Fable(fable) 사용률과 풀리는 시각을 JSON으로 출력한다. 토큰은 쓰지 않는다(API 호출 없음).

  usage_probe.py <계정> [<계정> ...]     # 계정: default 또는 $ORCH_ACCOUNTS_DIR/<이름>
  출력: {"<계정>": {"ok": true, "session": 5, "week": 87, "fable": 100,
                    "session_reset": "4:50am", "week_reset": "Nov 30 at 12pm", ..., "ts": <epoch>}}

화면 형식이 바뀌어 못 읽으면 ok=false와 이유를 낸다. 실행기는 그때 계정 풀 없이(호출한 세션 계정으로) 띄운다.
"""
import json
import os
import pty
import re
import select
import signal
import struct
import sys
import termios
import fcntl
import time

HOME = os.path.expanduser("~")
ACCOUNTS_DIR = os.environ.get("ORCH_ACCOUNTS_DIR") or os.path.join(HOME, ".claude-accounts")
PROBE_DIR = os.path.join(HOME, ".claude", "orch-probe")   # 신뢰 등록된 빈 폴더
ANSI = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]|\x1b\][^\x07\x1b]*(\x07|\x1b\\)|\x1b[()][0-9A-Za-z]|\x1b[=>78]")


def strip(b: bytes) -> str:
    t = b.decode("utf-8", "replace")
    t = re.sub(r"\x1b\[(\d*)C", lambda m: " " * int(m.group(1) or 1), t)   # 커서 오른쪽 이동 = 공백
    t = re.sub(r"\x1b\[\d*G", " ", t)                                          # 열 이동 = 공백
    t = ANSI.sub("", t)
    return t.replace("\r", "\n")


def config_dir(acct: str):
    return None if acct == "default" else os.path.join(ACCOUNTS_DIR, acct)


def probe(acct: str, timeout: float = 40.0) -> dict:
    env = dict(os.environ)
    env.pop("CLAUDE_CODE_EXPERIMENTAL_CODE_MODE", None)
    cd = config_dir(acct)
    if cd:
        if not os.path.isdir(cd):
            return {"ok": False, "error": "no such account dir"}
        env["CLAUDE_CONFIG_DIR"] = cd
    else:
        env.pop("CLAUDE_CONFIG_DIR", None)
    env["TERM"] = "xterm-256color"
    import shutil
    exe = shutil.which("claude") or next((c for c in (os.path.join(HOME, ".local/bin/claude"), "/opt/homebrew/bin/claude", "/usr/local/bin/claude") if os.path.exists(c)), None)
    if not exe:
        return {"ok": False, "error": "claude not found"}
    pid, fd = pty.fork()
    if pid == 0:                      # 자식: 무슨 일이 있어도 여기서 끝난다
        try:
            os.chdir(PROBE_DIR)
            os.execve(exe, [exe], env)
        finally:
            os._exit(127)
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 50, 160, 0, 0))
    buf, sent, t0, login_expired = b"", 0.0, time.time(), False
    try:
        while time.time() - t0 < timeout:
            r, _, _ = select.select([fd], [], [], 0.5)
            if r:
                try:
                    chunk = os.read(fd, 65536)
                except OSError:
                    break
                if not chunk:
                    break
                buf += chunk
            text = strip(buf[-20000:])
            if "trust this folder" in text:   # 신뢰 등록이 안 먹은 것. 키를 누르지 않고 실패로 낸다.
                return {"ok": False, "error": "probe folder not trusted for this account"}
            if not sent and ("? for shortcuts" in text or "for shortcuts" in text or "❯" in text) and time.time() - t0 > 3:
                os.write(fd, b"/usage")
                time.sleep(0.4)
                os.write(fd, b"\r")
                sent = time.time()
                buf = b""
                continue
            if sent:   # 한도 값은 늦게 올 수 있다: 세 칸이 다 보이면 끝, 아니면 최대 15초
                seen = strip(buf)
                if seen.count("% used") >= 3 or (seen.count("% used") >= 2 and time.time() - sent > 6) or time.time() - sent > 15:
                    time.sleep(0.5)
                    break
        if sent and not parse(strip(buf)).get("ok"):
            # 한도 칸이 없으면 로그인이 만료됐는지 /status로 본다("Login: Expired")
            os.write(fd, b"\x1b")
            time.sleep(0.5)
            os.write(fd, b"/status")
            time.sleep(0.4)
            os.write(fd, b"\r")
            st, t1 = b"", time.time()
            while time.time() - t1 < 5:
                r, _, _ = select.select([fd], [], [], 0.3)
                if r:
                    try:
                        st += os.read(fd, 65536)
                    except OSError:
                        break
            stt = strip(st)
            if "Expired" in stt or "Not logged in" in stt or "log in again" in stt:
                login_expired = True
    finally:
        # 얌전히 끈다(강제 종료하면 다음 실행 때 "fullscreen renderer didn't finish" 안내가 뜬다).
        try:
            os.write(fd, b"\x1b")
            time.sleep(0.5)
            os.write(fd, b"/exit")
            time.sleep(0.3)
            os.write(fd, b"\r")
        except OSError:
            pass
        for _ in range(30):
            try:
                done, _st = os.waitpid(pid, os.WNOHANG)
            except ChildProcessError:
                done = pid
            if done:
                break
            try:
                select.select([fd], [], [], 0.1) and os.read(fd, 65536)
            except OSError:
                pass
        else:
            for sig in (signal.SIGTERM, signal.SIGKILL):
                try:
                    os.kill(pid, sig)
                    time.sleep(0.5)
                except OSError:
                    break
            try:
                os.waitpid(pid, 0)
            except ChildProcessError:
                pass
        try:
            os.close(fd)
        except OSError:
            pass
    text = strip(buf)
    if login_expired:
        return {"ok": False, "error": "login expired - log in again"}
    return parse(text) if sent else {"ok": False, "error": "claude prompt not seen", "tail": text[-300:]}


def parse(text: str) -> dict:
    flat = re.sub(r"[ \t]+", " ", text)
    out = {"ok": False}
    for key, label in (("session", r"Current session"), ("week", r"Current week \(all models\)"), ("fable", r"Current week \(Fable\)")):
        m = re.search(label + r".*?(\d{1,3})% used(?:.*?Resets ([^(\n]+?)\s*\()?", flat, re.S)
        if m:
            out[key] = int(m.group(1))
            if m.group(2):
                out[key + "_reset"] = m.group(2).strip()
    if "session" in out and "week" in out:
        out["ok"] = True
        out.setdefault("fable", 0)      # Fable 칸이 없는 계정은 Fable 제한이 따로 없다고 본다
    else:
        out["error"] = "usage screen not parsed"
        out["tail"] = flat[-400:]
    return out


def main(accts):
    os.makedirs(PROBE_DIR, exist_ok=True)
    import subprocess
    subprocess.run([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "templates", "trust_dir.py"), PROBE_DIR],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    res = {}
    for a in accts:
        try:
            r = probe(a)
        except Exception as e:      # 한 계정 실패가 다른 계정을 막지 않게
            r = {"ok": False, "error": str(e)}
        r["ts"] = int(time.time())
        res[a] = r
    print(json.dumps(res, ensure_ascii=False))


if __name__ == "__main__":
    main(sys.argv[1:] or ["default"])
