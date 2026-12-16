#!/usr/bin/env bash
# herdr-orchestrate-kit 설치: herdr(없으면) + Claude Code 스킬 두 개(herdr-orchestrate, verify-law).
# 여러 번 돌려도 된다(멱등). 이미 설치된 스킬이 이 판과 다르면 ~/.claude/skill-backups/<스킬>.bak-<날짜>로 옮겨 두고 새로 깐다.
#
#   ./install.sh                       # 설치(터미널이면 출력 언어·리뷰·검증 설정을 묻는다)
#   ./install.sh --no-herdr            # herdr 설치는 건너뛴다(직접 설치할 때)
#   ./install.sh --yes                 # 묻지 않고 기본값(재설치면 지금 값 유지, 언어는 로캘로 판정)
#   ./install.sh --lang=en             # 출력 언어: ko | en | auto(LC_ALL·LC_MESSAGES·LANG로 판정)
#   ./install.sh --review=off --verify=4   # 묻지 않고 지정. 값: on | off | 1~4(그 난이도 이상만)
# 설치 뒤에는 Claude Code에서 /herdr-config 로 언제든 바꾼다.
#
# 환경변수: CLAUDE_SKILLS_DIR(기본 ~/.claude/skills), CLAUDE_COMMANDS_DIR(기본 ~/.claude/commands)
set -euo pipefail

SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SKILLS_DIR=${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}
BACKUP_DIR=$HOME/.claude/skill-backups      # skills 폴더 안에 두면 같은 이름 스킬이 두 번 읽힌다
USER_CONF_DIR=$HOME/.config/herdr-orchestrate
COMMANDS_DIR=${CLAUDE_COMMANDS_DIR:-$HOME/.claude/commands}
SKILLS="herdr-orchestrate verify-law"
INSTALL_HERDR=1 YES=0 REVIEW_ARG= VERIFY_ARG= LANG_ARG= SHOW_HELP=0
for a in "$@"; do
  case "$a" in
    --no-herdr) INSTALL_HERDR=0 ;;
    --yes|-y) YES=1 ;;
    --review=*) REVIEW_ARG=${a#*=} ;;
    --verify=*) VERIFY_ARG=${a#*=} ;;
    --lang=*) LANG_ARG=${a#*=} ;;
    -h|--help) SHOW_HELP=1 ;;
    *) echo "unknown option / 모르는 옵션: $a" >&2; exit 2 ;;
  esac
done

# ---- 출력 언어(ko|en). --lang → 지금 사용자 설정의 ORCH_LANG → 이전 버전 사용자(설정 파일은 있는데 ORCH_LANG 없음)는 ko → 로캘
UCONF=$USER_CONF_DIR/config.sh
auto_lang() { case "$(echo "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" | cut -c1-2 | tr 'KO' 'ko')" in ko) echo ko ;; *) echo en ;; esac; }
AUTO_LANG=$(auto_lang)
PREV_USER=0; [[ -f $UCONF ]] && PREV_USER=1
CUR_LANG=$(sed -nE "s/^[[:space:]]*(export[[:space:]]+)?ORCH_LANG=[\"']?([a-z]+).*/\2/p" "$UCONF" 2>/dev/null | tail -1 || true)
IL=$LANG_ARG
[[ -n $IL ]] || IL=$CUR_LANG
[[ -n $IL || $PREV_USER == 0 ]] || IL=ko
[[ $IL == ko || $IL == en ]] || IL=$AUTO_LANG
L() { if [[ $IL == en ]]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi; }   # L "한국어" "English"

if [[ $SHOW_HELP == 1 ]]; then
  if [[ $IL == en ]]; then cat <<'EOF'
herdr-orchestrate-kit installer: herdr (if missing) + two Claude Code skills (herdr-orchestrate, verify-law).
Safe to run again. If an installed skill differs from this version, it is moved to ~/.claude/skill-backups/<skill>.bak-<date> first.

  ./install.sh                       # install (in a terminal, asks for output language, review and verification)
  ./install.sh --no-herdr            # skip installing herdr (install it yourself)
  ./install.sh --yes                 # don't ask; use defaults (keep current values on reinstall; language from the locale)
  ./install.sh --lang=en             # output language: ko | en | auto (decided from LC_ALL / LC_MESSAGES / LANG)
  ./install.sh --review=off --verify=4   # set without asking. Values: on | off | 1-4 (that difficulty and above)
After installing, change these any time in Claude Code with /herdr-config.

Environment: CLAUDE_SKILLS_DIR (default ~/.claude/skills), CLAUDE_COMMANDS_DIR (default ~/.claude/commands)
EOF
  else sed -n '2,14p' "$0"; fi
  exit 0
fi
for v in "$REVIEW_ARG" "$VERIFY_ARG"; do
  [[ -z $v || $v =~ ^(on|off|[1-4])$ ]] || { L "--review/--verify 값은 on, off, 1~4: $v" "--review/--verify must be on, off or 1-4: $v" >&2; exit 2; }
done
[[ -z $LANG_ARG || $LANG_ARG =~ ^(ko|en|auto)$ ]] || { L "--lang 값은 ko, en, auto: $LANG_ARG" "--lang must be ko, en or auto: $LANG_ARG" >&2; exit 2; }

case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) IS_WIN=1 ;; *) IS_WIN=0 ;; esac   # 윈도우는 Git Bash에서 돌린다
PY=
for c in python3 python py; do
  command -v "$c" >/dev/null 2>&1 && "$c" -c 'import sys; sys.exit(0 if sys.version_info[0] == 3 else 1)' >/dev/null 2>&1 && { PY=$c; break; }
done
say()  { printf '\033[1m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[33m%s\033[0m %s\n' "$(L 주의: warning:)" "$*" >&2; }
ask() { # <질문> <기본 번호> <보기…> → 고른 번호
  local q=$1 def=$2 ans o; shift 2
  { echo; echo "$q"; local i=1; for o in "$@"; do echo "  $i) $o"; i=$((i+1)); done; } >&2
  read -r -p "  ${ASK_PROMPT:-$(L 번호 number)} [Enter=$def]: " ans </dev/tty || ans=
  [[ $ans =~ ^[1-9]$ && $ans -le $# ]] || ans=$def
  echo "$ans"; }
interactive=0; [[ $YES == 0 && -t 0 ]] && interactive=1

# ---- 0. 출력 언어 질문(맨 먼저). 이전 버전 사용자(설정 파일에 ORCH_LANG 없음)는 묻지 않고 ko로 둔다(지금 동작 유지).
LANG_SET=   # 사용자 설정에 적을 값(비우면 그대로)
if [[ -n $LANG_ARG ]]; then LANG_SET=$LANG_ARG
elif [[ $PREV_USER == 1 && -z $CUR_LANG ]]; then LANG_SET=ko
elif [[ $interactive == 1 ]]; then
  if [[ -n $CUR_LANG ]]; then keep="keep current / 지금 값 유지 ($CUR_LANG)"; def=4; else keep=; def=$([[ $AUTO_LANG == ko ]] && echo 1 || echo 2); fi
  n=$(ASK_PROMPT="번호 / number" ask "Output language / 출력 언어 — installer, task board, stage names, orch.sh messages" "$def" "한국어 (ko)" "English (en)" "auto — follow the locale / 로캘에 따라 (now: $AUTO_LANG)" ${keep:+"$keep"})
  case $n in 1) LANG_SET=ko ;; 2) LANG_SET=en ;; 3) LANG_SET=auto ;; esac
elif [[ -z $CUR_LANG ]]; then LANG_SET=$AUTO_LANG
fi
if [[ -n $LANG_SET ]]; then IL=$LANG_SET; [[ $IL == ko || $IL == en ]] || IL=$AUTO_LANG; fi

find_herdr() {
  command -v herdr 2>/dev/null && return 0
  local c; for c in /opt/homebrew/bin/herdr /usr/local/bin/herdr "$HOME/.local/bin/herdr" /home/linuxbrew/.linuxbrew/bin/herdr "$HOME/.herdr/bin/herdr.exe"; do
    [[ -x $c ]] && { echo "$c"; return 0; }
  done; return 1; }

# ---- 1. herdr
if h=$(find_herdr); then
  say "$(L "herdr 있음" "herdr found"): $h ($("$h" --version 2>/dev/null | head -1))"
elif [[ $INSTALL_HERDR == 0 ]]; then
  warn "$(L "herdr가 없다(--no-herdr로 건너뜀). 아래 방법 중 하나로 설치한다." "herdr is not installed (skipped with --no-herdr). Install it with one of the methods below.")"
  HERDR_MISSING=1
elif [[ $IS_WIN == 0 ]] && command -v brew >/dev/null 2>&1; then
  say "$(L "herdr 설치" "installing herdr"): brew install herdr"
  brew install herdr
else
  HERDR_MISSING=1
fi
if [[ ${HERDR_MISSING:-0} == 1 && $IS_WIN == 1 ]]; then
  if [[ $IL == en ]]; then cat >&2 <<'EOF'
  Installing herdr on Windows (https://herdr.dev, Apache-2.0) — in PowerShell:
    powershell -ExecutionPolicy Bypass -c "irm https://herdr.dev/install.ps1 | iex"
  Then open a new Git Bash window and check that 'herdr --version' works.
  The skill installation continues; you can use it as soon as herdr is installed.
EOF
  else cat >&2 <<'EOF'
  herdr 설치 방법(윈도우, https://herdr.dev, Apache-2.0) — PowerShell에서:
    powershell -ExecutionPolicy Bypass -c "irm https://herdr.dev/install.ps1 | iex"
  설치한 뒤 새 Git Bash 창을 열어 'herdr --version'이 되는지 본다.
  스킬 설치는 계속한다. herdr를 설치한 뒤 바로 쓸 수 있다.
EOF
  fi
elif [[ ${HERDR_MISSING:-0} == 1 ]]; then
  if [[ $IL == en ]]; then cat >&2 <<'EOF'
  Installing herdr (https://herdr.dev, Apache-2.0):
    - Homebrew (macOS, Linux):  brew install herdr
    - Official install script:  curl -fsSL https://herdr.dev/install.sh | sh
                                (installs to ~/.local/bin/herdr; add ~/.local/bin to PATH if it isn't there)
    - mise:                     mise use -g herdr
    - Download a binary:        https://github.com/herdrdev/herdr/releases
  The skill installation continues; you can use it as soon as herdr is installed.
EOF
  else cat >&2 <<'EOF'
  herdr 설치 방법(https://herdr.dev, Apache-2.0):
    - Homebrew(맥·리눅스):  brew install herdr
    - 공식 설치 스크립트:   curl -fsSL https://herdr.dev/install.sh | sh
                            (~/.local/bin/herdr 에 설치된다. ~/.local/bin 이 PATH에 없으면 추가한다)
    - mise:                 mise use -g herdr
    - 실행 파일 직접 받기:  https://github.com/herdrdev/herdr/releases
  스킬 설치는 계속한다. herdr를 설치한 뒤 바로 쓸 수 있다.
EOF
  fi
fi

# ---- 2. 요구사항 확인(없어도 설치는 하고 알린다)
command -v git >/dev/null 2>&1 || warn "$(L "git 이 없다. herdr-orchestrate가 쓴다." "git is not installed. herdr-orchestrate needs it.")"
[[ -n $PY ]] || { warn "$(L "파이썬 3(python3·python·py)이 없다. herdr-orchestrate가 쓴다." "Python 3 (python3 / python / py) is not installed. herdr-orchestrate needs it.")"; PY=python3; }
command -v claude >/dev/null 2>&1 || [[ -x $HOME/.local/bin/claude || -x $HOME/.local/bin/claude.exe ]] || warn "$(L "claude(Claude Code)가 PATH에 없다." "claude (Claude Code) is not on PATH.") https://claude.com/claude-code"

# ---- 3. 스킬 복사
mkdir -p "$SKILLS_DIR"
stamp=$(date +%Y%m%d-%H%M%S)
for s in $SKILLS; do
  src="$SRC/skills/$s" dst="$SKILLS_DIR/$s"
  [[ -f $src/SKILL.md ]] || { L "패키지에 $s 가 없다($src)" "$s is missing from the package ($src)" >&2; exit 1; }
  if [[ -e $dst || -L $dst ]]; then
    if diff -rq "$src" "$dst" >/dev/null 2>&1; then
      say "$s: $(L "이미 같은 판이 설치돼 있다" "the same version is already installed")"
      continue
    fi
    mkdir -p "$BACKUP_DIR"
    mv "$dst" "$BACKUP_DIR/$s.bak-$stamp"
    say "$s: $(L "기존 설치를 $BACKUP_DIR/$s.bak-$stamp 로 백업" "backed up the existing install to $BACKUP_DIR/$s.bak-$stamp")"
  fi
  cp -R "$src" "$dst"
  say "$s: $(L "$dst 에 설치" "installed to $dst")"
done

# ---- 3b. 슬래시 명령 /herdr-config (리뷰·verify-law·언어 켜고 끄기)
mkdir -p "$COMMANDS_DIR"
cdst="$COMMANDS_DIR/herdr-config.md"
if [[ -f $cdst ]] && ! cmp -s "$SRC/commands/herdr-config.md" "$cdst"; then
  mkdir -p "$BACKUP_DIR"; mv "$cdst" "$BACKUP_DIR/herdr-config.md.bak-$stamp"; say "/herdr-config: $(L "기존 파일 백업" "backed up the existing file")"
fi
cp "$SRC/commands/herdr-config.md" "$cdst"
say "$(L "/herdr-config 명령 설치" "installed the /herdr-config command"): $cdst"

# ---- 4. 실행 권한
o="$SKILLS_DIR/herdr-orchestrate"
chmod +x "$o"/bin/*.sh "$o"/bin/*.py "$o/templates/orch.sh" "$o/templates/trust_dir.py"

# ---- 5. 사용자 설정 파일(재설치해도 남는 곳). 있으면 건드리지 않는다.
if [[ ! -f $UCONF ]]; then
  mkdir -p "$USER_CONF_DIR"
  if [[ $IL == en ]]; then cat > "$UCONF" <<'EOF'
# herdr-orchestrate user settings. Read after the skill's config.sh and override it (kept across reinstalls).
# Uncomment only what you want to change. Full list: ~/.claude/skills/herdr-orchestrate/config.sh
# MODEL_FABLE=claude-opus-5-5      # use Opus if you can't access Fable
# ALLOC_code_4="opus xhigh"        # change one cell of the allocation table
# ORCH_POOL=0                      # turn the account pool off (auto: on if ~/.claude-accounts has accounts)
# ORCH_CODE_MODE=0                 # don't use the experimental Code Mode
EOF
  else cat > "$UCONF" <<'EOF'
# herdr-orchestrate 사용자 설정. 스킬의 config.sh 다음에 읽혀 그 값을 덮어쓴다(재설치해도 남는다).
# 바꿀 값만 주석을 풀어 적는다. 전체 목록은 ~/.claude/skills/herdr-orchestrate/config.sh 참고.
# MODEL_FABLE=claude-opus-5-5      # Fable에 접근할 수 없으면 Opus로
# ALLOC_code_4="opus xhigh"        # 배분표 칸 하나 바꾸기
# ORCH_POOL=0                      # 계정 풀 끄기(auto: ~/.claude-accounts 에 계정이 있으면 켬)
# ORCH_CODE_MODE=0                 # 실험적 코드모드를 쓰지 않기
EOF
  fi
  say "$(L "사용자 설정 파일 만듦" "created the user config file"): $UCONF"
fi

# ---- 5b. 언어·리뷰·verify-law 설정(설치할 때 고르고, 나중에는 /herdr-config로 바꾼다)
cfg() { ORCH_CONFIG=/nonexistent bash "$o/bin/orch.sh" config "$@" >/dev/null; }
has() { grep -qE "^[[:space:]]*$1=" "$UCONF" 2>/dev/null; }
if [[ -n $LANG_SET ]]; then cfg lang "$LANG_SET" || { warn "$(L "언어 설정 실패" "could not set the language"): $LANG_SET"; exit 2; }; fi
keep_lbl=$(L "지금 값 유지" "keep current value")
if [[ -n $REVIEW_ARG ]]; then cfg review "$REVIEW_ARG" || { warn "$(L "--review 값이 틀렸다" "invalid --review value"): $REVIEW_ARG"; exit 2; }
elif [[ $interactive == 1 ]]; then
  if has ORCH_REVIEW; then keep=$keep_lbl; else keep=; fi
  n=$(ask "$(L "리뷰어 — 일꾼이 끝낸 과제를 Fable high 리뷰어가 따로 검토할까?" "Reviewer — have a separate Fable high reviewer check each task a worker finishes?")" "$([[ -n $keep ]] && echo 4 || echo 1)" \
    "$(L "모든 과제 리뷰(권장)" "Review every task (recommended)")" "$(L "난이도 3 이상 과제만" "Only tasks at difficulty 3+")" "$(L "리뷰 끔" "No review")" ${keep:+"$keep"})
  case $n in 1) cfg review 1 ;; 2) cfg review 3 ;; 3) cfg review off ;; esac
elif ! has ORCH_REVIEW; then cfg review 1; fi
if [[ -n $VERIFY_ARG ]]; then cfg verify "$VERIFY_ARG" || { warn "$(L "--verify 값이 틀렸다" "invalid --verify value"): $VERIFY_ARG"; exit 2; }
elif [[ $interactive == 1 ]]; then
  if has ORCH_VERIFY_LAW; then keep=$keep_lbl; else keep=; fi
  n=$(ask "$(L "verify-law — 코딩 과제에 검증자·비판자·테스터를 따로 띄울까? (과제당 세션 2→4~5개)" "verify-law — run a separate verifier, critic and tester on coding tasks? (sessions per task: 2 → 4–5)")" "$([[ -n $keep ]] && echo 4 || echo 1)" \
    "$(L "코딩 난이도 3 이상(권장)" "Coding difficulty 3+ (recommended)")" "$(L "코딩 난이도 4만" "Coding difficulty 4 only")" "$(L "끔" "Off")" ${keep:+"$keep"})
  case $n in 1) cfg verify 3 ;; 2) cfg verify 4 ;; 3) cfg verify off ;; esac
elif ! has ORCH_VERIFY_LAW; then cfg verify 3; fi

# ---- 6. 완료 확인
fail=0
for s in $SKILLS; do [[ -f $SKILLS_DIR/$s/SKILL.md ]] || { warn "$(L "$s/SKILL.md 없음" "$s/SKILL.md is missing")"; fail=1; }; done
[[ -f $COMMANDS_DIR/herdr-config.md ]] || { warn "$(L "/herdr-config 명령 없음" "the /herdr-config command is missing")"; fail=1; }
bash -n "$o/bin/orch.sh" || { warn "$(L "orch.sh 문법 오류" "orch.sh has a syntax error")"; fail=1; }
for f in "$o"/bin/*.py "$o/templates/trust_dir.py"; do
  "$PY" -c 'import ast,sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$f" 2>/dev/null || { warn "$(L "파이썬 문법 확인 실패" "Python syntax check failed"): $f"; fail=1; }
done
ver=$(bash "$o/bin/orch.sh" version 2>/dev/null) || { warn "$(L "orch.sh version 실패" "orch.sh version failed")"; fail=1; }
[[ $fail == 0 ]] || { L "설치 확인 실패" "installation check failed" >&2; exit 1; }
say "$(L 완료 done): $ver"
ORCH_CONFIG=/nonexistent bash "$o/bin/orch.sh" config-show | sed 's/^/    /'
if [[ $IL == en ]]; then cat <<EOF

Next:
  1) Open a new Claude Code session and the skills are there. In any project, say "use herdr" to start conducting.
  2) Workers run with --dangerously-skip-permissions. Once, in a terminal, run
       claude --dangerously-skip-permissions
     yourself and accept the warning.
  3) Review, verification and language: in Claude Code, /herdr-config (e.g. /herdr-config review off, /herdr-config verify 4 --project, /herdr-config lang ko)
  4) Check: $o/bin/orch.sh which code:4
EOF
else cat <<EOF

다음:
  1) Claude Code를 새로 열면 스킬이 보인다. 아무 프로젝트에서 "herdr로 해"라고 하면 지휘를 시작한다.
  2) 일꾼은 --dangerously-skip-permissions로 뜬다. 처음 한 번은 터미널에서
       claude --dangerously-skip-permissions
     를 직접 실행해 경고에 동의해 둔다.
  3) 리뷰·검증·언어 바꾸기: Claude Code에서 /herdr-config (예: /herdr-config review off, /herdr-config verify 4 --project, /herdr-config lang en)
  4) 점검: $o/bin/orch.sh which code:4
EOF
fi
# 플러그인(herdr-orchestrate-kit)도 깔려 있으면 Claude Code가 스킬을 두 번 읽는다 → 하나만 쓰라고 알린다
for ip in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json" "$HOME/.claude/plugins/installed_plugins.json"; do
  if [[ -f $ip ]] && grep -q '"herdr-orchestrate-kit@' "$ip" 2>/dev/null; then
    warn "$(L "Claude Code 플러그인 herdr-orchestrate-kit도 깔려 있다. 스킬이 두 번 잡히니 하나만 쓴다(플러그인을 지우려면 Claude Code에서 /plugin uninstall herdr-orchestrate-kit@herdr-orchestrate-kit)." "the Claude Code plugin herdr-orchestrate-kit is also installed. The skills would load twice, so keep only one (to remove the plugin: /plugin uninstall herdr-orchestrate-kit@herdr-orchestrate-kit in Claude Code).")"
    break
  fi
done
[[ ${HERDR_MISSING:-0} == 1 ]] && warn "$(L "herdr를 아직 설치하지 않았다(위 안내 참고)." "herdr is not installed yet (see the instructions above).")"
exit 0
