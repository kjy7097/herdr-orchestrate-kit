#!/usr/bin/env bash
# herdr-orchestrate-kit 설치: herdr(없으면) + Claude Code 스킬 두 개(herdr-orchestrate, verify-law).
# 여러 번 돌려도 된다(멱등). 이미 설치된 스킬이 이 판과 다르면 ~/.claude/skill-backups/<스킬>.bak-<날짜>로 옮겨 두고 새로 깐다.
#
#   ./install.sh                       # 설치(터미널이면 리뷰·검증 설정을 묻는다)
#   ./install.sh --no-herdr            # herdr 설치는 건너뛴다(직접 설치할 때)
#   ./install.sh --yes                 # 묻지 않고 기본값(재설치면 지금 값 유지)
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
INSTALL_HERDR=1 YES=0 REVIEW_ARG= VERIFY_ARG=
for a in "$@"; do
  case "$a" in
    --no-herdr) INSTALL_HERDR=0 ;;
    --yes|-y) YES=1 ;;
    --review=*) REVIEW_ARG=${a#*=} ;;
    --verify=*) VERIFY_ARG=${a#*=} ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    *) echo "모르는 옵션: $a" >&2; exit 2 ;;
  esac
done
for v in "$REVIEW_ARG" "$VERIFY_ARG"; do
  [[ -z $v || $v =~ ^(on|off|[1-4])$ ]] || { echo "--review/--verify 값은 on, off, 1~4: $v" >&2; exit 2; }
done

case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) IS_WIN=1 ;; *) IS_WIN=0 ;; esac   # 윈도우는 Git Bash에서 돌린다
PY=
for c in python3 python py; do
  command -v "$c" >/dev/null 2>&1 && "$c" -c 'import sys; sys.exit(0 if sys.version_info[0] == 3 else 1)' >/dev/null 2>&1 && { PY=$c; break; }
done
say()  { printf '\033[1m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[33m주의:\033[0m %s\n' "$*" >&2; }

find_herdr() {
  command -v herdr 2>/dev/null && return 0
  local c; for c in /opt/homebrew/bin/herdr /usr/local/bin/herdr "$HOME/.local/bin/herdr" /home/linuxbrew/.linuxbrew/bin/herdr "$HOME/.herdr/bin/herdr.exe"; do
    [[ -x $c ]] && { echo "$c"; return 0; }
  done; return 1; }

# ---- 1. herdr
if h=$(find_herdr); then
  say "herdr 있음: $h ($("$h" --version 2>/dev/null | head -1))"
elif [[ $INSTALL_HERDR == 0 ]]; then
  warn "herdr가 없다(--no-herdr로 건너뜀). 아래 방법 중 하나로 설치한다."
  HERDR_MISSING=1
elif [[ $IS_WIN == 0 ]] && command -v brew >/dev/null 2>&1; then
  say "herdr 설치: brew install herdr"
  brew install herdr
else
  HERDR_MISSING=1
fi
if [[ ${HERDR_MISSING:-0} == 1 && $IS_WIN == 1 ]]; then
  cat >&2 <<'EOF'
  herdr 설치 방법(윈도우, https://herdr.dev, Apache-2.0) — PowerShell에서:
    powershell -ExecutionPolicy Bypass -c "irm https://herdr.dev/install.ps1 | iex"
  설치한 뒤 새 Git Bash 창을 열어 'herdr --version'이 되는지 본다.
  스킬 설치는 계속한다. herdr를 설치한 뒤 바로 쓸 수 있다.
EOF
elif [[ ${HERDR_MISSING:-0} == 1 ]]; then
  cat >&2 <<'EOF'
  herdr 설치 방법(https://herdr.dev, Apache-2.0):
    - Homebrew(맥·리눅스):  brew install herdr
    - 공식 설치 스크립트:   curl -fsSL https://herdr.dev/install.sh | sh
                            (~/.local/bin/herdr 에 설치된다. ~/.local/bin 이 PATH에 없으면 추가한다)
    - mise:                 mise use -g herdr
    - 실행 파일 직접 받기:  https://github.com/herdrdev/herdr/releases
  스킬 설치는 계속한다. herdr를 설치한 뒤 바로 쓸 수 있다.
EOF
fi

# ---- 2. 요구사항 확인(없어도 설치는 하고 알린다)
command -v git >/dev/null 2>&1 || warn "git 이 없다. herdr-orchestrate가 쓴다."
[[ -n $PY ]] || { warn "파이썬 3(python3·python·py)이 없다. herdr-orchestrate가 쓴다."; PY=python3; }
command -v claude >/dev/null 2>&1 || [[ -x $HOME/.local/bin/claude || -x $HOME/.local/bin/claude.exe ]] || warn "claude(Claude Code)가 PATH에 없다. https://claude.com/claude-code"

# ---- 3. 스킬 복사
mkdir -p "$SKILLS_DIR"
stamp=$(date +%Y%m%d-%H%M%S)
for s in $SKILLS; do
  src="$SRC/skills/$s" dst="$SKILLS_DIR/$s"
  [[ -f $src/SKILL.md ]] || { echo "패키지에 $s 가 없다($src)" >&2; exit 1; }
  if [[ -e $dst || -L $dst ]]; then
    if diff -rq "$src" "$dst" >/dev/null 2>&1; then
      say "$s: 이미 같은 판이 설치돼 있다"
      continue
    fi
    mkdir -p "$BACKUP_DIR"
    mv "$dst" "$BACKUP_DIR/$s.bak-$stamp"
    say "$s: 기존 설치를 $BACKUP_DIR/$s.bak-$stamp 로 백업"
  fi
  cp -R "$src" "$dst"
  say "$s: $dst 에 설치"
done

# ---- 3b. 슬래시 명령 /herdr-config (리뷰·verify-law 켜고 끄기)
mkdir -p "$COMMANDS_DIR"
cdst="$COMMANDS_DIR/herdr-config.md"
if [[ -f $cdst ]] && ! cmp -s "$SRC/commands/herdr-config.md" "$cdst"; then
  mkdir -p "$BACKUP_DIR"; mv "$cdst" "$BACKUP_DIR/herdr-config.md.bak-$stamp"; say "/herdr-config: 기존 파일 백업"
fi
cp "$SRC/commands/herdr-config.md" "$cdst"
say "/herdr-config 명령 설치: $cdst"

# ---- 4. 실행 권한
o="$SKILLS_DIR/herdr-orchestrate"
chmod +x "$o"/bin/*.sh "$o"/bin/*.py "$o/templates/orch.sh" "$o/templates/trust_dir.py"

# ---- 5. 사용자 설정 파일(재설치해도 남는 곳). 있으면 건드리지 않는다.
if [[ ! -f $USER_CONF_DIR/config.sh ]]; then
  mkdir -p "$USER_CONF_DIR"
  cat > "$USER_CONF_DIR/config.sh" <<'EOF'
# herdr-orchestrate 사용자 설정. 스킬의 config.sh 다음에 읽혀 그 값을 덮어쓴다(재설치해도 남는다).
# 바꿀 값만 주석을 풀어 적는다. 전체 목록은 ~/.claude/skills/herdr-orchestrate/config.sh 참고.
# MODEL_FABLE=claude-opus-5-5      # Fable에 접근할 수 없으면 Opus로
# ALLOC_code_4="opus xhigh"        # 배분표 칸 하나 바꾸기
# ORCH_POOL=0                      # 계정 풀 끄기(auto: ~/.claude-accounts 에 계정이 있으면 켬)
# ORCH_CODE_MODE=0                 # 실험적 코드모드를 쓰지 않기
EOF
  say "사용자 설정 파일 만듦: $USER_CONF_DIR/config.sh"
fi

# ---- 5b. 리뷰·verify-law 설정(설치할 때 고르고, 나중에는 /herdr-config로 바꾼다)
cfg() { ORCH_CONFIG=/nonexistent bash "$o/bin/orch.sh" config "$@" >/dev/null; }
has() { grep -qE "^[[:space:]]*$1=" "$USER_CONF_DIR/config.sh" 2>/dev/null; }
ask() { # <질문> <기본 번호> <보기…> → 고른 번호
  local q=$1 def=$2 ans; shift 2
  { echo; echo "$q"; local i=1; for o in "$@"; do echo "  $i) $o"; i=$((i+1)); done; } >&2
  read -r -p "  번호 [Enter=$def]: " ans </dev/tty || ans=
  [[ $ans =~ ^[1-9]$ && $ans -le $# ]] || ans=$def
  echo "$ans"; }
interactive=0; [[ $YES == 0 && -t 0 ]] && interactive=1
if [[ -n $REVIEW_ARG ]]; then cfg review "$REVIEW_ARG" || { warn "--review 값이 틀렸다: $REVIEW_ARG"; exit 2; }
elif [[ $interactive == 1 ]]; then
  if has ORCH_REVIEW; then keep="지금 값 유지"; else keep=; fi
  n=$(ask "리뷰어 — 일꾼이 끝낸 과제를 Fable high 리뷰어가 따로 검토할까?" "$([[ -n $keep ]] && echo 4 || echo 1)" "모든 과제 리뷰(권장)" "난이도 3 이상 과제만" "리뷰 끔" ${keep:+"$keep"})
  case $n in 1) cfg review 1 ;; 2) cfg review 3 ;; 3) cfg review off ;; esac
elif ! has ORCH_REVIEW; then cfg review 1; fi
if [[ -n $VERIFY_ARG ]]; then cfg verify "$VERIFY_ARG" || { warn "--verify 값이 틀렸다: $VERIFY_ARG"; exit 2; }
elif [[ $interactive == 1 ]]; then
  if has ORCH_VERIFY_LAW; then keep="지금 값 유지"; else keep=; fi
  n=$(ask "verify-law — 코딩 과제에 검증자·비판자·테스터를 따로 띄울까? (과제당 세션 2→4~5개)" "$([[ -n $keep ]] && echo 4 || echo 1)" "코딩 난이도 3 이상(권장)" "코딩 난이도 4만" "끔" ${keep:+"$keep"})
  case $n in 1) cfg verify 3 ;; 2) cfg verify 4 ;; 3) cfg verify off ;; esac
elif ! has ORCH_VERIFY_LAW; then cfg verify 3; fi

# ---- 6. 완료 확인
fail=0
for s in $SKILLS; do [[ -f $SKILLS_DIR/$s/SKILL.md ]] || { warn "$s/SKILL.md 없음"; fail=1; }; done
[[ -f $COMMANDS_DIR/herdr-config.md ]] || { warn "/herdr-config 명령 없음"; fail=1; }
bash -n "$o/bin/orch.sh" || { warn "orch.sh 문법 오류"; fail=1; }
for f in "$o"/bin/*.py "$o/templates/trust_dir.py"; do
  "$PY" -c 'import ast,sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$f" 2>/dev/null || { warn "파이썬 문법 확인 실패: $f"; fail=1; }
done
ver=$(bash "$o/bin/orch.sh" version 2>/dev/null) || { warn "orch.sh version 실패"; fail=1; }
[[ $fail == 0 ]] || { echo "설치 확인 실패" >&2; exit 1; }
say "완료: $ver"
ORCH_CONFIG=/nonexistent bash "$o/bin/orch.sh" config-show | sed 's/^/    /'
cat <<EOF

다음:
  1) Claude Code를 새로 열면 스킬이 보인다. 아무 프로젝트에서 "herdr로 해"라고 하면 지휘를 시작한다.
  2) 일꾼은 --dangerously-skip-permissions로 뜬다. 처음 한 번은 터미널에서
       claude --dangerously-skip-permissions
     를 직접 실행해 경고에 동의해 둔다.
  3) 리뷰·검증 켜고 끄기: Claude Code에서 /herdr-config (예: /herdr-config review off, /herdr-config verify 4 --project)
  4) 점검: $o/bin/orch.sh which code:4
EOF
[[ ${HERDR_MISSING:-0} == 1 ]] && warn "herdr를 아직 설치하지 않았다(위 안내 참고)."
exit 0
