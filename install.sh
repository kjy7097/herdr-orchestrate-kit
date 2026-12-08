#!/usr/bin/env bash
# herdr-orchestrate-kit 설치: herdr(없으면) + Claude Code 스킬 두 개(herdr-orchestrate, verify-law).
# 여러 번 돌려도 된다(멱등). 이미 설치된 스킬이 이 판과 다르면 ~/.claude/skill-backups/<스킬>.bak-<날짜>로 옮겨 두고 새로 깐다.
#
#   ./install.sh              # 설치
#   ./install.sh --no-herdr   # herdr 설치는 건너뛴다(직접 설치할 때)
#
# 환경변수: CLAUDE_SKILLS_DIR(기본 ~/.claude/skills)
set -euo pipefail

SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SKILLS_DIR=${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}
BACKUP_DIR=$HOME/.claude/skill-backups      # skills 폴더 안에 두면 같은 이름 스킬이 두 번 읽힌다
USER_CONF_DIR=$HOME/.config/herdr-orchestrate
SKILLS="herdr-orchestrate verify-law"
INSTALL_HERDR=1
for a in "$@"; do
  case "$a" in
    --no-herdr) INSTALL_HERDR=0 ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "모르는 옵션: $a" >&2; exit 2 ;;
  esac
done

say()  { printf '\033[1m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[33m주의:\033[0m %s\n' "$*" >&2; }

find_herdr() {
  command -v herdr 2>/dev/null && return 0
  local c; for c in /opt/homebrew/bin/herdr /usr/local/bin/herdr "$HOME/.local/bin/herdr" /home/linuxbrew/.linuxbrew/bin/herdr; do
    [[ -x $c ]] && { echo "$c"; return 0; }
  done; return 1; }

# ---- 1. herdr
if h=$(find_herdr); then
  say "herdr 있음: $h ($("$h" --version 2>/dev/null | head -1))"
elif [[ $INSTALL_HERDR == 0 ]]; then
  warn "herdr가 없다(--no-herdr로 건너뜀). 아래 방법 중 하나로 설치한다."
  HERDR_MISSING=1
elif command -v brew >/dev/null 2>&1; then
  say "herdr 설치: brew install herdr"
  brew install herdr
else
  HERDR_MISSING=1
fi
if [[ ${HERDR_MISSING:-0} == 1 ]]; then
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
for c in git python3; do command -v "$c" >/dev/null 2>&1 || warn "$c 가 없다. herdr-orchestrate가 쓴다."; done
command -v claude >/dev/null 2>&1 || [[ -x $HOME/.local/bin/claude ]] || warn "claude(Claude Code)가 PATH에 없다. https://claude.com/claude-code"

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

# ---- 6. 완료 확인
fail=0
for s in $SKILLS; do [[ -f $SKILLS_DIR/$s/SKILL.md ]] || { warn "$s/SKILL.md 없음"; fail=1; }; done
bash -n "$o/bin/orch.sh" || { warn "orch.sh 문법 오류"; fail=1; }
for f in "$o"/bin/*.py "$o/templates/trust_dir.py"; do
  python3 -c 'import ast,sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$f" 2>/dev/null || { warn "파이썬 문법 확인 실패: $f"; fail=1; }
done
ver=$(bash "$o/bin/orch.sh" version 2>/dev/null) || { warn "orch.sh version 실패"; fail=1; }
[[ $fail == 0 ]] || { echo "설치 확인 실패" >&2; exit 1; }
say "완료: $ver"
cat <<EOF

다음:
  1) Claude Code를 새로 열면 스킬이 보인다. 아무 프로젝트에서 "herdr로 해"라고 하면 지휘를 시작한다.
  2) 일꾼은 --dangerously-skip-permissions로 뜬다. 처음 한 번은 터미널에서
       claude --dangerously-skip-permissions
     를 직접 실행해 경고에 동의해 둔다.
  3) 점검: $o/bin/orch.sh which code:4
EOF
[[ ${HERDR_MISSING:-0} == 1 ]] && warn "herdr를 아직 설치하지 않았다(위 안내 참고)."
exit 0
