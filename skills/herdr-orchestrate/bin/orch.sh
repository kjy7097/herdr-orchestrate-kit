#!/usr/bin/env bash
# herdr-orchestrate 공용 실행기. 모든 프로젝트가 이 파일 하나를 쓴다.
# 프로젝트에는 설정(.orch/config.sh)과 이 파일을 부르는 짧은 shim(.orch/bin/orch.sh)만 둔다.
# 그래서 스킬만 고치면 다음 호출부터 모든 프로젝트가 같은 버전을 쓴다. bash 3.2(맥)·bash 5(리눅스) 겸용.
#
#   orch.sh init <프로젝트 루트> <herdr 세션명>    # .orch 뼈대·config.sh·shim 생성(옛 orch.sh는 .bak로 보관)
#   orch.sh version | doctor                       # 실행기 버전, 설정·shim·herdr 점검
#   orch.sh wt <TASK> [base]                       # worktree $WTROOT/<TASK>(브랜치 task/<TASK>) 생성 + 폴더 신뢰 등록, 경로 출력
#   orch.sh server                                 # 이 프로젝트의 herdr 세션 서버 시작(윈도우는 SSH가 끊겨도 살아 있게)
#   orch.sh pane <cwd> [탭이름]                    # 일꾼마다 새 탭(칸 나누기 금지), pane id 출력
#   orch.sh worker <배분> <name> <pane> <TASK>    # 일꾼 시작. 프롬프트만 보내고 반환(Fable이면 25초 한도 감시)
#   orch.sh watch <TASK> <pane> <name> [분]        # 인계 커밋까지 대기, 도중 한도면 자동 대체
#   orch.sh limited <pane>                         # 한도 화면이면 종료 코드 0
#   orch.sh sweep                                  # 모든 탭을 훑어 한도에 걸린 일꾼·리뷰어를 대체
#   orch.sh fallback <name> <pane> <TASK> [배분]   # 한도에 걸린 일꾼을 끄고 같은 pane·worktree에서 이어서
#   orch.sh review-claude <TASK> <pane> <wt> [배분] [base]  # Claude 리뷰어(기본 review=Opus xhigh, 코드모드). REVIEW_WAIT=1이면 판정 출력 후 종료
#   orch.sh handoff <TASK> [pane] [name]           # 인계·리뷰 메모가 커밋돼 있으면 출력(없으면 1). pane을 주면 한도도 확인
#   orch.sh review <TASK> <pane> <wt>              # Codex 리뷰어(선택, Codex 크레딧이 있을 때)
#   orch.sh policy [TASK]                          # 이 과제에 리뷰·verify-law를 쓰는지(ORCH_REVIEW·ORCH_VERIFY_LAW 설정) 출력
#   orch.sh config [show | review on|off|1-4 | verify on|off|1-4 | lang ko|en|auto] [--project]   # 리뷰·verify-law·출력 언어(Claude에서는 /herdr-config)
#   orch.sh models [TASK]                          # 과제별로 실제 띄운 모델·계정 기록(.orch/models.log) — 사용자 보고용
#   orch.sh usage [refresh]                        # 계정 풀(선택 기능): 계정별 5시간·주간·Fable 사용률과 도는 일꾼 수
#   orch.sh which <배분>                           # 배분이 어떤 모델·effort·코드모드로 풀리는지만 출력
#   orch.sh exit <pane>                            # pane의 claude 종료(확인창 Esc → /exit → Ctrl+C 두 번, 꺼졌는지 확인)
#   orch.sh merge <TASK>                           # $BASE에 --no-ff 병합 + worktree·브랜치 정리
#   orch.sh board [status|init|build|off]          # 과제 현황판(선택): init = 켜고 만들고 주기 갱신 등록, off = 끄고 다시 안 물음
#   orch.sh board share [on|only|off]             # 공유용 판(과제 번호·단계·상태·만든 때만). only = 전체 판은 웹에 링크하지 않음
#   orch.sh stage <TASK> <단계> [누가]             # 현황판에 단계 적기(개발 중·수정 중·테스터 확인·검증자 검토·대기 — …·합침, 영어 단계도 받음)
#
# 배분 = <카테고리>:<난이도>[+code]  (괄호는 상대 비용, 5.5 세대 측정값, Sonnet 5.5 Max=100. Max effort는 쓰지 않는다)
#   난이도 1 단순(틀대로, 틀리면 바로 보임)  2 보통(할 일은 분명한데 손이 많이 감)
#          3 까다로움(판단이 조금 필요, 틀리면 다시 해야 함)  4 어려움(설계·판단이 핵심, 틀려도 조용히 결과가 망가짐)
#   code      1 Opus medium(25)   2 Opus high(33)     3 Opus xhigh(60)    4 Opus xhigh(60)
#   doc       1 Sonnet high(16)   2 Opus medium(25)   3 Sonnet xhigh(33)  4 Opus xhigh(60)   보고서·사업계획·문서
#   ppt       1 Sonnet medium(9)  2 Sonnet high(16)   3 Sonnet xhigh(33)  4 Opus xhigh(60)   PPT·엑셀·발표자료
#   research  1 Sonnet high(16)   2 Opus medium(25)   3 Opus high(33)     4 Opus xhigh(60)   조사·요약·정리
#   review    Opus xhigh (리뷰는 항상)
#   sec       1 Opus medium  2 Opus high  3 Opus xhigh  4 Mythos 5.2 high   보안·방어 전용. review-sec = Mythos high
#             Mythos는 ORCH_MYTHOS=1일 때만(승인된 계정 전용). 아니거나 막히면 Opus xhigh
#   auto      지시서 .orch/tasks/<TASK>.md 의 "배분: code:4" 줄을 읽는다
#   코드모드: code·review는 항상 켠다. 다른 카테고리도 코드를 고치면 +code를 붙인다(예: doc:3+code).
#   모델 ID·배분표 칸은 스킬의 config.sh(또는 ~/.config/herdr-orchestrate/config.sh)에서 바꾼다.
#   계정 풀(선택): 계정이 여러 개면 상한(5시간<90%·주간<95%·Fable<95%) 안의 계정 중 주간 리셋이 가장 빠른 계정부터 쓴다.
#   한도에 걸리면 그 계정을 "resets …" 시각까지 풀에서 빼고 다른 계정으로 이어서 띄운다. Fable로 바꿔 둔 칸은
#   Fable 여유가 있는 계정이 하나도 없을 때 Opus xhigh로 대체한다. ORCH_POOL=0이면 풀 없이 지휘 세션 계정, ORCH_ACCOUNT=<계정>이면 고정.
#   옛 이름: fable=code:4, opus-high=code:2, opus=code:1, sonnet=research:1, opusmax=code:4(Fable로 바꿔 둔 칸이면 Opus xhigh로 대체)
#   출력 언어: ORCH_LANG=ko|en|auto (auto: LC_ALL·LC_MESSAGES·LANG가 ko로 시작하면 한국어, 아니면 영어)
ORCH_VERSION=1.7.0
SELF="${BASH_SOURCE[0]}"
SKILL_DIR=$(cd "$(dirname "$SELF")/.." && pwd)
TRUST_PY="$SKILL_DIR/templates/trust_dir.py"
die() { echo "orch: $*" >&2; exit 1; }
lower() { echo "$1" | tr '[:upper:]' '[:lower:]'; }
# ---- 출력 언어(ko|en|auto): 사람이 읽는 출력만 바꾼다(기계가 읽는 models.log·policy 키 등은 그대로).
# 설정 파일 순서는 다른 값과 같고, 환경변수로 준 ORCH_LANG이 맨 마지막에 이긴다. auto는 LC_ALL → LC_MESSAGES → LANG.
_ORCH_LANG_ENV=$ORCH_LANG
orch_lang() { local v=$_ORCH_LANG_ENV; [[ -n $v ]] || v=$ORCH_LANG
  [[ $v == ko || $v == en ]] || case "$(lower "$(echo "${LC_ALL:-${LC_MESSAGES:-$LANG}}" | cut -c1-2)")" in ko) v=ko ;; *) v=en ;; esac
  OL=$v; }
L() { if [[ $OL == en ]]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi; }   # L "한국어" "English"
orch_lang
# ---- 플랫폼: 맥·리눅스, 윈도우(Git Bash). 윈도우에서는 herdr 탭 셸이 기본 PowerShell이고, python3 대신 python·py가 있다.
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) IS_WIN=1 ;; *) IS_WIN=0 ;; esac
find_py() { local c; for c in ${ORCH_PYTHON:-} python3 python py; do
  command -v "$c" >/dev/null 2>&1 && "$c" -c 'import sys; sys.exit(0 if sys.version_info[0] == 3 else 1)' >/dev/null 2>&1 && { echo "$c"; return 0; }
  done; return 1; }
PY=$(find_py) || PY=python3
[[ $IS_WIN == 1 ]] && export PYTHONUTF8=1 PYTHONIOENCODING=utf-8   # 윈도우 파이썬 출력(cp949)에서 한글이 깨지지 않게
# 윈도우 네이티브 프로그램(PowerShell 탭 등)에 넘길 경로: /c/foo → C:/foo
winpath() { if [[ $IS_WIN == 1 ]] && command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else echo "$1"; fi; }

# ---- 설정 읽기: 전역(스킬 config.sh → 사용자 덮어쓰기) → 프로젝트(shim이 넘긴 ORCH_CONFIG 또는 git 최상위의 .orch/config.sh)
# shellcheck disable=SC1090
[[ -f $SKILL_DIR/config.sh ]] && source "$SKILL_DIR/config.sh"
USER_CONFIG=${HERDR_ORCH_USER_CONFIG:-$HOME/.config/herdr-orchestrate/config.sh}
# shellcheck disable=SC1090
[[ -f $USER_CONFIG ]] && source "$USER_CONFIG"
orch_lang
if [[ -z $ORCH_CONFIG ]]; then
  top=$(git rev-parse --show-toplevel 2>/dev/null) && ORCH_CONFIG="$top/.orch/config.sh"
fi
export ORCH_CONFIG
if [[ $1 != init && $1 != version && $1 != help && -n $1 ]]; then
  # usage·which는 프로젝트 밖(설정 없음)에서도 본다
  [[ -f $ORCH_CONFIG || $1 == usage || $1 == which || $1 == policy || $1 == config || $1 == config-show ]] || die "$(L "설정이 없다($ORCH_CONFIG). 'orch.sh init <루트> <세션>'으로 만든다." "no config ($ORCH_CONFIG). Create it with 'orch.sh init <root> <session>'.")"
  # shellcheck disable=SC1090
  [[ -f $ORCH_CONFIG ]] && source "$ORCH_CONFIG"
fi
orch_lang
MODEL_FABLE=${MODEL_FABLE:-claude-fable-5-2}; MODEL_MYTHOS=${MODEL_MYTHOS:-claude-mythos-5-2}
MODEL_OPUS=${MODEL_OPUS:-claude-opus-5-6};   MODEL_SONNET=${MODEL_SONNET:-claude-sonnet-5-6}
ORCH_MYTHOS=${ORCH_MYTHOS:-0}
ORCH_CODE_MODE=${ORCH_CODE_MODE:-1}
CODEX_MODEL=${CODEX_MODEL:-gpt-6.2-astra}
ORCH_REVIEW=${ORCH_REVIEW:-1}; ORCH_REVIEW_MIN=${ORCH_REVIEW_MIN:-1}
ORCH_VERIFY_LAW=${ORCH_VERIFY_LAW:-1}; ORCH_VERIFY_LAW_MIN=${ORCH_VERIFY_LAW_MIN:-3}
ORCH_VERIFY_LAW_CATS=${ORCH_VERIFY_LAW_CATS:-code sec}   # verify-law를 거는 카테고리(코딩 과제만)
ORCH_ACCOUNTS_DIR=${ORCH_ACCOUNTS_DIR:-$HOME/.claude-accounts}
[[ $IS_WIN == 1 ]] && ORCH_ACCOUNTS_DIR=$(winpath "$ORCH_ACCOUNTS_DIR")
export ORCH_ACCOUNTS_DIR ORCH_MYTHOS_EMAILS ORCH_MYTHOS_ACCOUNTS ORCH_POOL_EXCLUDE ORCH_CONDUCTOR_ACCOUNT \
  ORCH_MAX_SESSION ORCH_MAX_WEEK ORCH_MAX_FABLE ORCH_FABLE_RESERVE ORCH_USAGE_TTL
WTROOT=${WTROOT:-$ROOT-wt}
BASE=${BASE:-main}
WORKSPACE=${WORKSPACE:-}             # 비우면 세션의 첫 작업 공간(없으면 만든다)
REVIEW_WAIT=${REVIEW_WAIT:-1}        # 1: review-claude가 리뷰 커밋까지 기다림 / 0: 띄우고 바로 반환(handoff로 확인)
REVIEW_MIN=${REVIEW_MIN:-30}
REVIEW_EXTRA=${REVIEW_EXTRA:-}       # 리뷰 프롬프트 끝에 붙일 프로젝트 요구(영문)
TEST_CMD=${TEST_CMD:-}
REVIEW_FOCUS=${REVIEW_FOCUS:-"correctness bugs (especially errors that would silently produce wrong results), constraint violations"}
if [[ -z $HERDR ]]; then
  HERDR=$(command -v herdr 2>/dev/null)
  for c in /opt/homebrew/bin/herdr "$HOME/.local/bin/herdr" /usr/local/bin/herdr; do [[ -z $HERDR && -x $c ]] && HERDR=$c; done
fi
hd() { "$HERDR" --session "$SESSION" "$@"; }
# 실행기 버전이 바뀐 뒤 이 프로젝트에서 처음 부르면 한 번 알린다. 오래 켜 둔 지휘 세션이 옛 규칙으로 지휘하지 않게.
if [[ -n $ROOT && -d $ROOT/.orch && $(cat "$ROOT/.orch/.orch-version" 2>/dev/null) != "$ORCH_VERSION" ]]; then
  L "orch: 공용 실행기가 $ORCH_VERSION 으로 바뀌었다. 지휘자는 $SKILL_DIR/SKILL.md 를 지금 다시 읽는다(배분은 '배분: code:4' 형식, 'worker auto', 'watch', 'models')." "orch: the shared runner changed to $ORCH_VERSION. Conductor: re-read $SKILL_DIR/SKILL.md now (allocation line 'Allocation: code:4', 'worker auto', 'watch', 'models')." >&2
  echo "$ORCH_VERSION" > "$ROOT/.orch/.orch-version" 2>/dev/null
fi
# ---- 계정 풀(선택 기능): 이 기기의 계정들(default=~/.claude, $ORCH_ACCOUNTS_DIR/*)을 하나의 사용량처럼 쓴다.
# 일꾼마다 여유가 있는 계정으로 띄운다(bin/pool.py, 사용량을 10분마다 읽음). 계정은 일꾼 탭마다 CLAUDE_CONFIG_DIR로 지정한다.
# ORCH_POOL=auto(기본)면 $ORCH_ACCOUNTS_DIR 에 로그인된 계정이 있을 때만 켠다. 계정 하나면 ~/.claude 그대로 돈다.
POOL_PY="$SKILL_DIR/bin/pool.py"
pool() { ORCH_LANG=$OL "$PY" "$POOL_PY" "$@"; }
ORCH_POOL=${ORCH_POOL:-auto}
if [[ $ORCH_POOL == auto ]]; then
  [[ $(pool accounts 2>/dev/null | grep -c .) -gt 1 ]] && ORCH_POOL=1 || ORCH_POOL=0
fi
if [[ -n $CLAUDE_CONFIG_DIR && $(cd "$CLAUDE_CONFIG_DIR" 2>/dev/null && pwd -P) != $(cd "$HOME/.claude" 2>/dev/null && pwd -P) ]]; then
  CALLER_ACCT=$(basename "$CLAUDE_CONFIG_DIR"); CALLER_DIR=$CLAUDE_CONFIG_DIR
else
  CALLER_ACCT=default; CALLER_DIR=
fi
use_acct() {   # ACCT(이름)와 ACCT_DIR(비우면 기본 ~/.claude)를 정한다
  ACCT=$1 ACCT_DIR=
  if [[ $1 != default ]]; then
    ACCT_DIR="$ORCH_ACCOUNTS_DIR/$1"; [[ $1 == "$CALLER_ACCT" && -n $CALLER_DIR ]] && ACCT_DIR=$CALLER_DIR
  fi; }
use_acct "${ORCH_ACCOUNT:-$CALLER_ACCT}"
WSP="You are an unattended Herdr worker building one task of an already-approved plan. Do not brainstorm, do not write plans, do not ask questions. Follow .orch/WORKER.md and your task brief. Work only inside the current git worktree."
RSP="You are an unattended Herdr reviewer. Do not brainstorm or ask questions. Do not modify code; only write and commit your review file."

# ---- 배분 → 모델·effort·코드모드
# 기본 배분표. config.sh의 ALLOC_<카테고리>_<난이도>(ALLOC_review, ALLOC_review_sec)가 있으면 그 칸은 그 값을 쓴다.
table_default() { case "$1" in
  code:1) echo "opus medium" ;;   code:2) echo "opus high" ;;    code:3) echo "opus xhigh" ;;   code:4|review) echo "opus xhigh" ;;
  doc:1) echo "sonnet high" ;;    doc:2) echo "opus medium" ;;   doc:3) echo "sonnet xhigh" ;;  doc:4) echo "opus xhigh" ;;
  ppt:1) echo "sonnet medium" ;;  ppt:2) echo "sonnet high" ;;   ppt:3) echo "sonnet xhigh" ;;  ppt:4) echo "opus xhigh" ;;
  research:1) echo "sonnet high" ;; research:2) echo "opus medium" ;; research:3) echo "opus high" ;; research:4) echo "opus xhigh" ;;
  # 보안·방어 전용. Mythos는 승인된 조직·계정의 보안 목적에만 쓴다. 일반 과제(code·doc·ppt·research·review)에는 쓰지 않는다.
  sec:1) echo "opus medium" ;;    sec:2) echo "opus high" ;;     sec:3) echo "opus xhigh" ;;    sec:4|review-sec) echo "mythos high" ;;
  *) return 1 ;; esac; }
table() {
  local v="ALLOC_$(echo "$1" | tr ':-' '__')"
  table_default "$1" >/dev/null || return 1
  if [[ -n ${!v} ]]; then echo "${!v}"; else table_default "$1"; fi; }
legacy() { case "$1" in   # 옛 tier 이름(기존 지시서·메모 호환)
  fable) echo code:4 ;; opus-high) echo code:2 ;; opus) echo code:1 ;; sonnet) echo research:1 ;;
  opusmax|fable-alt) echo 'code:4!alt' ;; *) echo "$1" ;; esac; }
model_id() { case "$1" in fable) echo "$MODEL_FABLE" ;; mythos) echo "$MODEL_MYTHOS" ;; opus) echo "$MODEL_OPUS" ;; sonnet) echo "$MODEL_SONNET" ;; *) echo "$1" ;; esac; }
brief_spec() { # 지시서의 "배분: code:4" 줄
  local f; for f in "$ROOT/.orch/tasks/$1.md" "$WTROOT/$1/.orch/tasks/$1.md"; do
    [[ -f $f ]] && { grep -m1 -E '^[*_ ]*(배분|Allocation)[*_ ]*:' "$f" | sed -E 's/^[^:]*:[*_ ]*//; s/[` ]//g; s/[(].*//'; return; }
  done; }
# resolve <배분> [TASK] → "배분 모델 effort 코드모드(0/1) 대체여부(0/1)"
resolve() {
  local s=$1 cm=0 alt=0 me m e
  [[ $s == auto ]] && { s=$(brief_spec "$2"); [[ -n $s ]] || { L "orch: $2 지시서에 '배분: <카테고리>:<난이도>' 줄이 없다" "orch: brief $2 has no 'Allocation: <category>:<difficulty>' line" >&2; return 1; }; }
  s=$(legacy "$s")
  [[ $s == *'!alt' ]] && { alt=1; s=${s%!alt}; }
  [[ $s == *+code ]] && { cm=1; s=${s%+code}; }
  [[ $s == code:* || $s == review || $s == sec:* || $s == review-sec ]] && cm=1
  me=$(table "$s") || { L "orch: 모르는 배분 '$1' (예: code:4, doc:2, ppt:1, research:3, doc:3+code)" "orch: unknown allocation '$1' (e.g. code:4, doc:2, ppt:1, research:3, doc:3+code)" >&2; return 1; }
  m=${me% *}; e=${me#* }
  # Mythos를 쓰지 않는 설치(기본)는 보안 과제도 Opus xhigh로 띄운다.
  [[ $m == mythos && $ORCH_MYTHOS != 1 ]] && { m=opus; e=xhigh; }
  if [[ ( $m == fable || $m == mythos ) && $alt == 1 ]]; then m=opus; e=xhigh; else alt=0; fi
  [[ $ORCH_CODE_MODE == 1 ]] || cm=0
  echo "$s $m $e $cm $alt"; }
# choose: 모델(m e alt)을 보고 계정을 고른다(ACCT 설정). Fable 여유가 있는 계정이 하나도 없으면 Opus xhigh로 바꾼다.
choose() {
  local a=
  ALT_LABEL=$(L "Fable 대체" "Fable fallback")
  if [[ $m == mythos && ( -n $ORCH_ACCOUNT || $ORCH_POOL == 0 ) ]]; then
    # 계정 고정 프로젝트나 풀을 끈 설치는 Mythos도 그 계정에서만 띄운다.
    use_acct "${ORCH_ACCOUNT:-$CALLER_ACCT}"; return 0
  fi
  if [[ $m == mythos ]]; then
    # Mythos는 허용된 계정(pool.py: ORCH_MYTHOS_EMAILS/ORCH_MYTHOS_ACCOUNTS)에만. 모두 막히면 Opus xhigh.
    a=$(pool pick mythos "$CALLER_ACCT")
    if [[ -z $a ]]; then
      L "orch: Mythos를 쓸 수 있는 계정에 여유가 없다 → Opus xhigh로 띄움(보안 요청 일부를 거절할 수 있음)" "orch: no Mythos-enabled account has headroom → launching Opus xhigh (it may refuse some security requests)" >&2
      m=opus e=xhigh ALT_LABEL=$(L "Mythos 대체" "Mythos fallback"); alt=1
    fi
    [[ -n $a ]] || a=$(pool pick other "$CALLER_ACCT")
    [[ -n $a ]] || a=$CALLER_ACCT
    use_acct "$a"; return 0
  fi
  if [[ -n $ORCH_ACCOUNT || $ORCH_POOL == 0 ]]; then
    use_acct "${ORCH_ACCOUNT:-$CALLER_ACCT}"
    if [[ $m == fable ]] && pool flagged "$ACCT" fable; then L "orch: $ACCT 계정 Fable 한도 기록 → Opus xhigh로 띄움" "orch: account $ACCT has a Fable limit on record → launching Opus xhigh" >&2; m=opus e=xhigh alt=1; fi
    return 0
  fi
  if [[ $m == fable ]]; then
    a=$(pool pick fable "$CALLER_ACCT")
    [[ -n $a ]] || { L "orch: Fable 여유가 있는 계정이 없다 → Opus xhigh로 띄움" "orch: no account has Fable headroom → launching Opus xhigh" >&2; m=opus e=xhigh alt=1; }
  fi
  [[ -n $a ]] || a=$(pool pick other "$CALLER_ACCT")
  [[ -n $a ]] || { a=$CALLER_ACCT; L "orch: 계정 풀에 여유 있는 계정이 없다(한도·읽기 실패) → 지휘 세션 계정 $a로 띄움" "orch: no account in the pool has headroom (limits or read failures) → launching on the conductor's account $a" >&2; }
  use_acct "$a"; }
# 한도 화면 문구는 자주 바뀐다. 지금까지 본 것:
#   "You've reached your Fable limit … Switch models?", "Fable limit reached · continuing on …",
#   "You've hit your Fable limit · resets <날짜> at <시각> … Stop and wait / Wait here / Switch to usage credits",
#   "Usage limit reached · set to continue automatically at <시각>"
# 사용량 경고 띠("… of your weekly Fable limit · resets <날짜>")는 한도가 아니다. 막힘 화면에만 나오는 말만 본다
# (경고 띠를 막힘으로 오판하면 여유 있는 계정이 며칠씩 풀에서 빠진다). 종류는 LIMIT_KIND(fable|mythos|all).
is_limited() {
  local s; s=$(hd pane read "$1" 2>/dev/null); LIMIT_KIND=
  if [[ $s == *"Mythos limit"* ]]; then
    [[ $s == *"hit your Mythos limit"* || $s == *"reached your Mythos limit"* || $s == *"Mythos limit reached"* || $s == *"usage credits"* || $s == *"Stop and wait"* || $s == *"limit to reset"* ]] && { LIMIT_KIND=mythos; return 0; }
    return 1
  fi
  if [[ $s == *"Fable limit"* ]]; then
    # 5시간 한도 창과 주간 Fable 경고 띠가 함께 보일 수 있다. Fable 이름이 든 막힘 문구만 Fable로 — 나머지는 아래 전체 한도 검사로.
    [[ $s == *"hit your Fable limit"* || $s == *"reached your Fable limit"* || $s == *"Fable limit reached"* ]] && { LIMIT_KIND=fable; return 0; }
  fi
  if [[ $s == *"limit"* && ( $s == *"hit your"* || $s == *"reached your"* ) && ( $s == *"Stop and wait"* || $s == *"usage credits"* || $s == *"limit to reset"* ) ]]; then
    LIMIT_KIND=all; return 0
  fi
  if [[ $s == *"Usage limit reached"* && ( $s == *"ontinu"*"automatically"* || $s == *"limit resets"* ) ]]; then
    LIMIT_KIND=all; return 0
  fi
  return 1; }
# mark_limited <pane> <계정> <fable|all>: 화면의 "resets Nov 30 at 12pm" 같은 문구로 풀리는 시각을 구해
# 그 계정을 그때까지 풀에서 뺀다(~/.claude/orch-state, 기기 공용). 못 읽으면 12시간 뒤.
mark_limited() {
  local scr until; scr=$(hd pane read "$1" 2>/dev/null)
  until=$(printf '%s' "$scr" | "$PY" -c '
import re, sys, time, datetime as D
t = sys.stdin.read()
# 예: "resets Nov 30 at 12pm", "resets Dec 4, 6am (UTC)", "resets 10pm (Asia/Seoul)". 괄호 안 시간대가 있으면 그 시간대로 읽는다.
m = re.search(r"resets\s+(?:on\s+)?(?:([A-Z][a-z]{2})\w*\s+(\d{1,2})(?:,?\s+\d{4})?,?\s*(?:at\s+)?)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)(?:\s*\(([^)]+)\))?", t, re.I)
u = None
if m:
    mon, day, h, mi, ap, tzn = m.groups(); h = int(h) % 12 + (12 if ap.lower() == "pm" else 0); mi = int(mi or 0)
    tz = None
    if tzn:
        try:
            from zoneinfo import ZoneInfo; tz = ZoneInfo(tzn.strip())
        except Exception:
            tz = D.timezone.utc if tzn.strip().upper() in ("UTC", "GMT") else None
    now = D.datetime.now(tz) if tz else D.datetime.now()
    try:
        if mon:
            d = D.datetime.strptime("%s %s %d" % (mon[:3].title(), day, now.year), "%b %d %Y").replace(hour=h, minute=mi, tzinfo=tz)
            if d < now - D.timedelta(days=1): d = d.replace(year=now.year + 1)
        else:
            d = now.replace(hour=h, minute=mi, second=0, microsecond=0)
            if d <= now: d += D.timedelta(days=1)
        u = int(d.timestamp())
    except ValueError:
        pass
print(u or int(time.time()) + 12 * 3600)' 2>/dev/null)
  [[ $until =~ ^[0-9]+$ ]] || until=$(( $(date +%s) + 43200 ))
  pool mark "${2:-$ACCT}" "${3:-fable}" "$until"
  local ud; ud=$(date -r "$until" '+%m-%d %H:%M' 2>/dev/null || date -d "@$until" '+%m-%d %H:%M')
  L "orch: ${2:-$ACCT} 계정 ${3:-fable} 한도 → ${ud}까지 풀에서 뺌" "orch: account ${2:-$ACCT} hit its ${3:-fable} limit → out of the pool until $ud" >&2; }
# 한도에 걸린 뒤 다시 띄울 배분: 풀이 켜져 있으면 같은 배분(걸린 계정은 빠졌으니 다른 계정이 골라지고,
# Fable 여유가 있는 계정이 없으면 choose가 Opus xhigh로 바꾼다). 풀이 꺼져 있으면 Fable 한도는 !alt, 전체 한도는 대체 불가.
next_spec() {
  if [[ -z $ORCH_ACCOUNT && $ORCH_POOL != 0 ]]; then echo "$1"
  elif [[ -n $ORCH_ACCOUNT && ( $1 == sec:4 || $1 == review-sec ) ]]; then L "orch: 계정 고정($ORCH_ACCOUNT) 프로젝트라 Mythos 한도에 다른 계정으로 옮기지 않는다. 리셋을 기다린다." "orch: this project is pinned to account $ORCH_ACCOUNT, so a Mythos limit does not move to another account. Waiting for the reset." >&2; return 1
  elif [[ ( $1 == sec:4 || $1 == review-sec ) && $2 == mythos ]]; then echo "code:4"   # 풀 없음: Mythos 한도면 Opus xhigh로
  elif [[ ( $1 == sec:4 || $1 == review-sec ) && $2 == fable ]]; then echo "$1!alt"   # 풀 없음: Fable 한도면 Opus xhigh로
  elif [[ -n $ORCH_ACCOUNT && -n $3 && $3 != "$ORCH_ACCOUNT" ]]; then echo "$1"   # 걸린 계정이 고정 계정이 아니면(고정 전에 띄운 일꾼) 고정 계정으로 다시 띄운다
  elif [[ $2 == fable ]]; then echo "$1!alt"
  else L "orch: $ACCT 계정의 5시간·주간 한도다. 계정 풀이 꺼져 있어 다른 계정으로 옮길 수 없다. 리셋을 기다린다." "orch: account $ACCT hit its 5-hour/weekly limit. The account pool is off, so it can't move to another account. Waiting for the reset." >&2; return 1; fi; }
log_acct() { grep " $1 $2 배분=" "$ROOT/.orch/models.log" 2>/dev/null | tail -1 | sed -nE 's/.*계정=([^ ]+).*/\1/p'; }
# pane에서 claude가 아직 도는지(셸이 아니라 claude가 전면 프로세스인지)
# 윈도우의 herdr는 process-info에 탭 셸(PowerShell)만 보여 준다 → 셸의 자식 프로세스 중 claude를 직접 찾는다.
claude_alive() {
  if [[ $IS_WIN == 1 ]]; then
    local sp n
    sp=$(hd pane process-info --pane "$1" 2>/dev/null | "$PY" -c 'import json,sys;print(json.load(sys.stdin)["result"]["process_info"]["shell_pid"])' 2>/dev/null | tr -d '\r')
    [[ $sp =~ ^[0-9]+$ ]] || return 2
    n=$(powershell.exe -NoProfile -NonInteractive -Command "@(Get-CimInstance Win32_Process -Filter 'ParentProcessId=$sp' | Where-Object { \$_.Name -like 'claude*' }).Count" 2>/dev/null | tr -d '\r')
    [[ $n =~ ^[0-9]+$ && $n -gt 0 ]]; return
  fi
  hd pane process-info --pane "$1" 2>/dev/null | "$PY" -c '
import json, sys
try: ps = json.load(sys.stdin)["result"]["process_info"]["foreground_processes"]
except Exception: sys.exit(2)
sys.exit(0 if any("claude" in (p.get("argv0","") + " " + " ".join(p.get("argv") or [])[:60]) for p in ps) else 1)'; }
# 탭 셸 종류: ps(PowerShell·pwsh) | cmd | sh(bash·zsh 등). 일꾼 실행 명령을 그 셸 문법으로 만든다.
pane_shell() {
  local n; n=$(hd pane process-info --pane "$1" 2>/dev/null | "$PY" -c '
import json, os, sys
try:
    i = json.load(sys.stdin)["result"]["process_info"]; ps = i.get("foreground_processes") or []
    sp = i.get("shell_pid"); p = next((x for x in ps if x.get("pid") == sp), ps[0] if ps else {})
    print(os.path.basename((p.get("argv0") or p.get("name") or "").replace("\\", "/")).lower())
except Exception:
    pass' 2>/dev/null | tr -d '\r')
  case "$n" in powershell*|pwsh*) echo ps ;; cmd*) echo cmd ;; "") [[ $IS_WIN == 1 ]] && echo ps || echo sh ;; *) echo sh ;; esac; }
ps_q() { local s=${1//\'/\'\'}; printf "'%s'" "$s"; }   # PowerShell 작은따옴표 문자열
dialog_up() { local s; s=$(hd pane read "$1" 2>/dev/null); [[ $s == *"Esc to cancel"* || $s == *"Enter to confirm"* ]]; }
# claude를 끈다. 확인창이 떠 있는 동안에는 Enter·숫자를 절대 보내지 않는다(한도 창 기본값은 "Stop and wait",
# 3번은 사용 크레딧). Esc로 창을 닫고 → 창이 없을 때만 /exit → 그래도 살아 있으면 Ctrl+C 두 번.
stop_claude() {
  local p=$1 i
  claude_alive "$p" || return 0
  for i in 1 2 3; do dialog_up "$p" || break; hd pane send-keys "$p" esc >/dev/null; sleep 1.5; claude_alive "$p" || return 0; done
  if ! dialog_up "$p"; then
    hd pane send-text "$p" "/exit" >/dev/null; sleep 0.3; hd pane send-keys "$p" Enter >/dev/null; sleep 3
    claude_alive "$p" || return 0
  fi
  for i in 1 2; do hd pane send-keys "$p" ctrl+c >/dev/null; sleep 0.7; hd pane send-keys "$p" ctrl+c >/dev/null; sleep 2; claude_alive "$p" || return 0; done
  L "orch: $p 의 claude가 꺼지지 않는다. 화면을 확인한다('$HERDR --session $SESSION pane read $p')." "orch: claude in $p won't exit. Check the screen ('$HERDR --session $SESSION pane read $p')." >&2; return 1; }

# 이 기기의 사용 가능 메모리(GB, 정수). 메모리가 모자란 기기에 일꾼을 더 띄우지 않는다.
free_gb() {
  if [[ $(uname) == Darwin ]]; then
    vm_stat | awk -v ps="$(pagesize)" '/Pages free/{f=$3}/Pages inactive/{i=$3}/Pages speculative/{s=$3}/Pages purgeable/{p=$4}END{printf "%d", (f+i+s+p)*ps/1073741824}'
  else awk '/MemAvailable/{a=$2}/MemFree/{f=$2}END{printf "%d", (a?a:f)/1048576}' /proc/meminfo; fi; }   # Git Bash에는 MemAvailable이 없다
ORCH_MIN_FREE_GB=${ORCH_MIN_FREE_GB:-3}   # 이보다 적으면 새 일꾼·리뷰어를 띄우지 않는다(0이면 끔)
# ---- 모든 Claude 일꾼·리뷰어는 이 함수 하나로 띄운다(코드모드·확인창 처리가 갈라지지 않게).
# launch <pane> <모델> <effort> <코드모드 0/1> <system-prompt> <첫 프롬프트>
launch() {
  local pane=$1 args="--model $(model_id "$2") --effort $3" cm=$4 sp=$5 prompt=$6 env scr ready=0 trusted=0 i
  local fg; fg=$(free_gb 2>/dev/null)
  if [[ $ORCH_MIN_FREE_GB != 0 && $fg =~ ^[0-9]+$ && $fg -lt $ORCH_MIN_FREE_GB ]]; then
    L "orch: 이 기기 사용 가능 메모리 ${fg}GB < ${ORCH_MIN_FREE_GB}GB → 일꾼을 띄우지 않는다. 끝난 일꾼 탭을 닫거나 메모리 여유가 있는 기기에서 띄운다(ORCH_MIN_FREE_GB로 조정)." "orch: only ${fg}GB of memory available on this machine (< ${ORCH_MIN_FREE_GB}GB) → not launching a worker. Close finished worker tabs or launch on a machine with more free memory (adjust with ORCH_MIN_FREE_GB)." >&2
    exit 4
  fi
  [[ $cm == 1 ]] && env="export CLAUDE_CODE_EXPERIMENTAL_CODE_MODE=1" || env="unset CLAUDE_CODE_EXPERIMENTAL_CODE_MODE"
  # 앞 claude가 아직 떠 있으면 아래 명령이 그 claude 입력창으로 들어간다 → 띄우지 않는다.
  claude_alive "$pane" && die "$(L "$pane 에 claude가 아직 떠 있다. 'orch.sh exit $pane' 뒤에 다시 띄운다." "claude is still running in $pane. Run 'orch.sh exit $pane' first, then launch again.")"
  # clear: 앞 일꾼이 남긴 화면 글자(bypass permissions, 한도 문구)가 준비·한도 판정을 속이지 않게 한다.
  local sh cmdline; sh=$(pane_shell "$pane")
  case "$sh" in
    ps)   # PowerShell(윈도우 기본 탭 셸)
      cmdline="Clear-Host; "
      if [[ -n $ACCT_DIR ]]; then cmdline+="\$env:CLAUDE_CONFIG_DIR=$(ps_q "$(winpath "$ACCT_DIR")"); "
      else cmdline+="Remove-Item Env:CLAUDE_CONFIG_DIR -ErrorAction SilentlyContinue; "; fi
      if [[ $cm == 1 ]]; then cmdline+="\$env:CLAUDE_CODE_EXPERIMENTAL_CODE_MODE='1'; "
      else cmdline+="Remove-Item Env:CLAUDE_CODE_EXPERIMENTAL_CODE_MODE -ErrorAction SilentlyContinue; "; fi
      cmdline+="claude $args --dangerously-skip-permissions --append-system-prompt $(ps_q "$sp")" ;;
    cmd) die "$(L "$pane 탭 셸이 cmd.exe다. herdr 설정 [terminal] default_shell 을 powershell.exe(또는 Git Bash bash.exe)로 바꾼다." "the tab shell in $pane is cmd.exe. Set herdr's [terminal] default_shell to powershell.exe (or Git Bash bash.exe).")" ;;
    *)
      local acct_env="unset CLAUDE_CONFIG_DIR"; [[ -n $ACCT_DIR ]] && acct_env="export CLAUDE_CONFIG_DIR='$(winpath "$ACCT_DIR")'"
      cmdline="clear; $acct_env; $env; claude $args --dangerously-skip-permissions --append-system-prompt '$sp'" ;;
  esac
  hd pane run "$pane" "$cmdline" >/dev/null || die "$(L "pane run 실패($pane)" "pane run failed ($pane)")"
  # 확인창 자동 처리: 폴더 신뢰 → "Yes, I trust this folder", 코드모드 → "Yes".
  # 둘 다 기본값이 No라 Down·Enter. 30초 안에 준비 화면이 안 뜨면 과제를 보내지 않고 실패(Enter가 No를 누르는 사고 방지).
  for i in $(seq 1 30); do
    sleep 1
    scr=$(hd pane read "$pane" 2>/dev/null)
    if [[ $trusted == 0 && $scr == *"trust this folder"* ]]; then
      hd pane send-keys "$pane" Down >/dev/null; sleep 0.5; hd pane send-keys "$pane" Enter >/dev/null; trusted=1; sleep 2; continue
    fi
    if [[ $scr == *"Enter to confirm"* && $scr == *"Code Mode"* ]]; then
      hd pane send-keys "$pane" Down >/dev/null; sleep 0.5; hd pane send-keys "$pane" Enter >/dev/null; sleep 3; ready=1; break
    fi
    [[ $scr == *"bypass permissions"* || $scr == *"Code Mode (experimental) is on"* ]] && { ready=1; break; }
  done
  [[ $ready == 1 ]] || die "$(L "30초 안에 claude 준비 화면이 안 떴다. '$HERDR --session $SESSION pane read $pane'로 확인(처음이면 'claude --dangerously-skip-permissions'를 한 번 직접 실행해 경고에 동의해 둔다)" "claude's ready screen did not appear within 30 seconds. Check with '$HERDR --session $SESSION pane read $pane' (first time? run 'claude --dangerously-skip-permissions' once yourself and accept the warning)")"
  if [[ $cm == 1 ]]; then
    scr=$(hd pane read "$pane" 2>/dev/null)
    [[ $scr == *"isn't available"* ]] && L "orch: 경고 — $pane 코드모드를 쓸 수 없다고 나온다(ORCH_CODE_MODE=0으로 끌 수 있다)." "orch: warning — $pane says Code Mode isn't available (turn it off with ORCH_CODE_MODE=0)." >&2
  fi
  hd pane send-text "$pane" "$prompt" >/dev/null; sleep 0.5
  hd pane send-keys "$pane" Enter >/dev/null
}

# ---- 리뷰·verify-law 켜고 끄기. 과제 난이도는 지시서의 '배분: code:3' 줄에서 읽는다(없으면 4로 본다).
task_level() { local s; s=$(brief_spec "$1"); s=${s%+code}; [[ $s =~ :([1-4]) ]] && echo "${BASH_REMATCH[1]}" || echo 4; }
review_on() { # <TASK> → 0이면 리뷰한다. ORCH_REVIEW_FORCE=1이면 설정과 상관없이 한다.
  [[ $ORCH_REVIEW_FORCE == 1 ]] && return 0
  [[ $ORCH_REVIEW == 0 ]] && { POLICY_WHY="ORCH_REVIEW=0"; return 1; }
  [[ -n $1 && $(task_level "$1") -lt $ORCH_REVIEW_MIN ]] && { POLICY_WHY="$(L 난이도 difficulty) $(task_level "$1") < ORCH_REVIEW_MIN=$ORCH_REVIEW_MIN"; return 1; }
  return 0; }
verify_on() { # <TASK> → 0이면 verify-law(검증자·비판자·테스터)를 쓴다. 코딩 과제(ORCH_VERIFY_LAW_CATS)에만.
  [[ $ORCH_VERIFY_LAW == 0 ]] && { POLICY_WHY="ORCH_VERIFY_LAW=0"; return 1; }
  local cat; cat=$(brief_spec "$1"); cat=${cat%%:*}; cat=${cat%%+*}
  if [[ -n $1 && -n $cat && " $ORCH_VERIFY_LAW_CATS " != *" $cat "* ]]; then POLICY_WHY="$(L "코딩 과제가 아님(" "not a coding task (")$cat)"; return 1; fi
  [[ -n $1 && $(task_level "$1") -lt $ORCH_VERIFY_LAW_MIN ]] && { POLICY_WHY="$(L 난이도 difficulty) $(task_level "$1") < ORCH_VERIFY_LAW_MIN=$ORCH_VERIFY_LAW_MIN"; return 1; }
  return 0; }
review_prompt() { # <TASK>
  local t=""; [[ -n $TEST_CMD ]] && t=" and run '$TEST_CMD'"
  echo "Review task $1: read .orch/tasks/$1.md (brief), .orch/WORKER.md, CLAUDE.md if present, .orch/handoff/$1.md, then inspect 'git diff ${2:-$BASE}...HEAD'$t. Judge only: meets the brief's Interfaces/tests/outputs, $REVIEW_FOCUS. A handoff note over 15 lines is a FIX. Write .orch/review/$1.md, max 10 lines: first line 'VERDICT: PASS' or 'VERDICT: FIX', then findings (file:line, what, why). Commit it with message 'review: $1'. Reply 'REVIEWED $1'. $REVIEW_EXTRA"; }
logm() { # 과제별 실제 모델 기록(사용자 보고에 쓴다)
  echo "$(date '+%m-%d %H:%M') $1 $2 배분=$3 → $4 $5 codemode=$6 계정=$ACCT$( [[ $7 == 1 ]] && echo " (${ALT_LABEL:-Fable 대체})")" >> "$ROOT/.orch/models.log"; }
committed() { git -C "$1" log -1 --format=%s -- "$2" 2>/dev/null | grep -q .; }
# 설정 파일에 KEY=VALUE 줄을 쓴다(같은 키가 있으면 그 줄을 바꾼다). set_kv <파일> K=V [K=V…]
set_kv() { local f=$1; shift; mkdir -p "$(dirname "$f")"; touch "$f"
  ORCH_KV_NOTE=$(L "orch.sh로 설정" "set by orch.sh") "$PY" - "$f" "$@" <<'PYEOF'
import os, re, sys
f, pairs = sys.argv[1], [a.split("=", 1) for a in sys.argv[2:]]
note = os.environ.get("ORCH_KV_NOTE") or "orch.sh"
lines = open(f, encoding="utf-8").read().splitlines()
for k, v in pairs:
    pat = re.compile(r"^\s*(export\s+)?" + re.escape(k) + r"=")
    for i, l in enumerate(lines):
        if pat.match(l):
            lines[i] = "%s=%s   # %s" % (k, v, note); break
    else:
        lines.append("%s=%s   # %s" % (k, v, note))
open(f, "w", encoding="utf-8").write("\n".join(lines) + "\n")
PYEOF
}
# ---- 과제 현황판(선택): 프로젝트 설정 BOARD=on이면 일꾼·리뷰·병합 때 단계를 스스로 적고 판을 다시 만든다.
#   BOARD(on|off|비움=아직 안 물음) · BOARD_OUT(기본 $ROOT/.orch/board) · BOARD_NAME(기본 $SESSION)
#   BOARD_LINK_DIR(웹 서버가 내보내는 폴더 — 있으면 그 안에 BOARD_NAME 링크) · BOARD_URL(그 서버 주소) · BOARD_INTERVAL(초, 기본 120)
BOARD_OUT=${BOARD_OUT:-${ROOT:+$ROOT/.orch/board}}; BOARD_NAME=${BOARD_NAME:-$SESSION}; BOARD_INTERVAL=${BOARD_INTERVAL:-120}
#   BOARD_SHARE(on|only|비움) · BOARD_SHARE_OUT(기본 $ROOT/.orch/board-share). 전체 판 폴더와 반드시 다른 폴더다(폴더째 내보내도 전체 판이 따라가지 않게).
BOARD_SHARE_OUT=${BOARD_SHARE_OUT:-${ROOT:+$ROOT/.orch/board-share}}
share_on() { [[ $BOARD_SHARE == on || $BOARD_SHARE == only ]]; }
board_on() { [[ $BOARD == on || $BOARD == 1 ]]; }
board_build() { ROOT=$ROOT WTROOT=$WTROOT BASE=$BASE SESSION=$SESSION HERDR=$HERDR BOARD_OUT=$BOARD_OUT BOARD_TITLE=${BOARD_TITLE:-} \
  BOARD_INTERVAL=$BOARD_INTERVAL BOARD_SHARE_OUT=$(share_on && echo "$BOARD_SHARE_OUT") ORCH_LANG=$OL ORCH_POOL=$ORCH_POOL POOL_PY=$POOL_PY "$PY" "$SKILL_DIR/bin/taskboard.py"; }
# 일꾼·리뷰·병합에서 부른다. 판이 꺼져 있으면 아무것도 안 하고, 켜져 있으면 뒤에서 조용히(부른 쪽 출력·시간을 건드리지 않게).
board_auto() { board_on || return 0; ( exec bash "$SELF" stage "$@" ) >/dev/null 2>&1 </dev/null & }
board_label() { echo "herdr-orchestrate.board.$(echo "$BOARD_NAME" | tr -c 'A-Za-z0-9._\n-' '_')"; }
# 웹 서버 폴더에 링크를 맞춘다: 전체 판은 <이름>(share only면 뺀다), 공유용 판은 <이름>-share(share가 꺼져 있으면 뺀다)
board_link() { # <링크 이름> <대상 폴더 — 비우면 링크를 지운다>
  local l="$BOARD_LINK_DIR/$1"
  if [[ -n $2 ]]; then ln -sfn "$2" "$l" && L "링크: $l → $2" "link: $l → $2"
  elif [[ -L $l ]]; then rm -f "$l" && L "링크 지움: $l" "link removed: $l"; fi; }
board_links() {
  [[ -n $BOARD_LINK_DIR ]] || return 0
  [[ -d $BOARD_LINK_DIR ]] || { L "BOARD_LINK_DIR($BOARD_LINK_DIR)이 이 기기에 없다 — 파일로만 본다" "BOARD_LINK_DIR ($BOARD_LINK_DIR) does not exist on this machine — view the file directly"; return 0; }
  board_link "$BOARD_NAME" "$(board_on && [[ $BOARD_SHARE != only ]] && echo "$BOARD_OUT")"
  board_link "$BOARD_NAME-share" "$(board_on && share_on && echo "$BOARD_SHARE_OUT")"; }
share_url() { if [[ -n $BOARD_URL && -n $BOARD_LINK_DIR && -d $BOARD_LINK_DIR ]]; then echo "${BOARD_URL%/}/$BOARD_NAME-share/"
  else echo "file://$(winpath "$BOARD_SHARE_OUT")/index.html"; fi; }
board_url() { if [[ $BOARD_SHARE != only && -n $BOARD_URL && -n $BOARD_LINK_DIR && -d $BOARD_LINK_DIR ]]; then echo "${BOARD_URL%/}/$BOARD_NAME/"
  else echo "file://$(winpath "$BOARD_OUT")/index.html"; fi; }
# 주기 갱신은 launchd·cron의 빈 환경에서 돈다 → 등록할 때 부른 쪽 로캘(LC_ALL·LC_MESSAGES·LANG)을 같이 넣어
# ORCH_LANG=auto인 판이 주기마다 다른 언어로 바뀌지 않게 한다. ORCH_LANG 자체는 넣지 않는다(나중의 'config lang'을 덮는다).
board_locale() { local v; for v in LC_ALL LC_MESSAGES LANG; do [[ -n ${!v} && ${!v} =~ ^[A-Za-z0-9_.@-]+$ ]] && echo "$v=${!v}"; done; }
board_plist() {   # <label>
  local kv envx=""; for kv in $(board_locale); do envx+="<key>${kv%%=*}</key><string>${kv#*=}</string>"; done
  cat <<PLEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$1</string>
<key>ProgramArguments</key><array><string>/bin/bash</string><string>$ROOT/.orch/bin/orch.sh</string><string>board</string><string>build</string></array>
<key>StartInterval</key><integer>$BOARD_INTERVAL</integer>
<key>RunAtLoad</key><true/>
<key>EnvironmentVariables</key><dict><key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin</string>$envx</dict>
<key>StandardOutPath</key><string>${TMPDIR:-/tmp}/$1.log</string>
<key>StandardErrorPath</key><string>${TMPDIR:-/tmp}/$1.log</string>
</dict></plist>
PLEOF
}
board_cronline() {   # <label> <분>
  local loc; loc=$(board_locale | tr '\n' ' ')
  echo "*/$2 * * * * $loc/bin/bash '$ROOT/.orch/bin/orch.sh' board build >/dev/null 2>&1 # $1"; }
board_schedule() {   # 주기 갱신 등록(on) / 해제(off). 맥 launchd, 리눅스 crontab. 윈도우는 단계가 바뀔 때만 다시 만든다.
  local label; label=$(board_label)
  local mins=$(( (BOARD_INTERVAL + 59) / 60 )); [[ $mins -lt 1 ]] && mins=1
  if [[ -n $BOARD_SCHEDULE_DRY ]]; then   # 시험용: 등록하지 않고 만들 plist·cron 줄만 보여 준다
    [[ $1 == off ]] && return 0
    board_plist "$label"; board_cronline "$label" "$mins"; return 0
  fi
  if [[ $(uname -s) == Darwin ]]; then
    local plist="$HOME/Library/LaunchAgents/$label.plist" dom="gui/$(id -u)"
    launchctl bootout "$dom/$label" 2>/dev/null
    if [[ $1 == off ]]; then rm -f "$plist"; L "주기 갱신 해제: $label" "periodic refresh removed: $label"; return 0; fi
    mkdir -p "$HOME/Library/LaunchAgents"
    board_plist "$label" > "$plist"
    # SSH 세션에서도 되게 load 대신 bootstrap
    launchctl bootstrap "$dom" "$plist" 2>/dev/null && L "주기 갱신: launchd $label (${BOARD_INTERVAL}초마다)" "periodic refresh: launchd $label (every ${BOARD_INTERVAL}s)" || L "주기 갱신 등록 실패(launchd) — 단계가 바뀔 때만 다시 만든다" "could not register periodic refresh (launchd) — the board is rebuilt only when a stage changes" >&2
  elif [[ $IS_WIN == 1 ]]; then
    [[ $1 == off ]] || L "윈도우: 주기 갱신은 걸지 않는다 — 일꾼·리뷰·병합·stage 때마다 다시 만든다" "Windows: no periodic refresh — the board is rebuilt on every worker, review, merge and stage"
  elif command -v crontab >/dev/null 2>&1; then
    local mark="# $label" cur; cur=$(crontab -l 2>/dev/null | grep -vF "$mark")
    if [[ $1 == off ]]; then printf '%s\n' "$cur" | grep . | crontab - 2>/dev/null || crontab -r 2>/dev/null; L "주기 갱신 해제: crontab" "periodic refresh removed: crontab"; return 0; fi
    { printf '%s\n' "$cur" | grep .; board_cronline "$label" "$mins"; } | crontab - \
      && L "주기 갱신: crontab ${mins}분마다" "periodic refresh: crontab every ${mins} min" || L "주기 갱신 등록 실패(crontab)" "could not register periodic refresh (crontab)" >&2
  else [[ $1 == off ]] || L "주기 갱신 도구가 없다(crontab) — 단계가 바뀔 때만 다시 만든다" "no scheduler available (crontab) — the board is rebuilt only when a stage changes"; fi
}

usage_en() { cat <<'USAGE_EN'
herdr-orchestrate shared runner. Every project uses this one file; a project keeps only its config
(.orch/config.sh) and a short shim (.orch/bin/orch.sh) that calls it. Works on bash 3.2 (macOS) and bash 5 (Linux).

  orch.sh init <project root> <herdr session>    # create the .orch skeleton, config.sh and shim (an old orch.sh is kept as .bak)
  orch.sh version | doctor                       # runner version; check config, shim and herdr
  orch.sh wt <TASK> [base]                       # create worktree $WTROOT/<TASK> (branch task/<TASK>), trust the folder, print its path
  orch.sh server                                 # start this project's herdr session server (on Windows it survives SSH disconnects)
  orch.sh pane <cwd> [tab name]                  # one new tab per worker (no split panes); prints the pane id
  orch.sh worker <alloc> <name> <pane> <TASK>    # start a worker: send the prompt and return (watches 25 s for a Fable limit)
  orch.sh watch <TASK> <pane> <name> [min]       # wait for the handoff commit; replace the worker automatically on a limit
  orch.sh limited <pane>                         # exit code 0 if the pane shows a limit screen
  orch.sh sweep                                  # scan every tab and replace workers/reviewers that hit a limit
  orch.sh fallback <name> <pane> <TASK> [alloc]  # stop a limited worker and continue in the same pane and worktree
  orch.sh review-claude <TASK> <pane> <wt> [alloc] [base]  # Claude reviewer (default review = Opus xhigh, Code Mode). REVIEW_WAIT=1: print the verdict, then exit
  orch.sh handoff <TASK> [pane] [name]           # print the handoff/review notes if committed (else exit 1). With a pane, also checks for a limit
  orch.sh review <TASK> <pane> <wt>              # Codex reviewer (optional, needs Codex credits)
  orch.sh policy [TASK]                          # whether this task gets review / verify-law (ORCH_REVIEW, ORCH_VERIFY_LAW)
  orch.sh config [show | review on|off|1-4 | verify on|off|1-4 | lang ko|en|auto] [--project]   # review, verify-law, output language (/herdr-config in Claude)
  orch.sh models [TASK]                          # models and accounts actually launched per task (.orch/models.log), for reporting
  orch.sh usage [refresh]                        # account pool (optional): 5-hour / weekly / Fable usage per account, running workers
  orch.sh which <alloc>                          # only show which model, effort and Code Mode an allocation resolves to
  orch.sh exit <pane>                            # stop claude in a pane (Esc dialogs → /exit → Ctrl+C twice, then verify)
  orch.sh merge <TASK>                           # --no-ff merge into $BASE, then remove the worktree and branch
  orch.sh board [status|init|build|off]          # task board (optional): init = enable, build, schedule refresh; off = disable, don't ask again
  orch.sh board share [on|only|off]              # shareable page (task IDs, stage, status, time only); only = don't link the full board
  orch.sh stage <TASK> <stage> [who]             # record a stage on the board (developing · fixing · tester check · verifier review · waiting — … · merged)

Allocation = <category>:<difficulty>[+code]  (relative cost in parentheses, measured on the 5.5 generation, Sonnet 5.5 Max = 100; Max effort is never used)
  difficulty 1 simple (follows a pattern; mistakes show at once)   2 moderate (clear, but a lot of work)
             3 tricky (needs some judgment; mistakes mean redoing)  4 hard (design and judgment are the core; mistakes silently break results)
  code      1 Opus medium(25)   2 Opus high(33)     3 Opus xhigh(60)    4 Opus xhigh(60)
  doc       1 Sonnet high(16)   2 Opus medium(25)   3 Sonnet xhigh(33)  4 Opus xhigh(60)   reports, plans, documents
  ppt       1 Sonnet medium(9)  2 Sonnet high(16)   3 Sonnet xhigh(33)  4 Opus xhigh(60)   slides, spreadsheets
  research  1 Sonnet high(16)   2 Opus medium(25)   3 Opus high(33)     4 Opus xhigh(60)   research, summaries
  review    Opus xhigh (always)
  sec       1 Opus medium  2 Opus high  3 Opus xhigh  4 Mythos 5.2 high   security/defense only. review-sec = Mythos high
            Mythos only with ORCH_MYTHOS=1 (approved accounts). Otherwise, or if blocked: Opus xhigh
  auto      read the "Allocation: code:4" line of the brief .orch/tasks/<TASK>.md (the Korean label works too)
  Code Mode: always on for code and review. Add +code to other categories when they edit code (e.g. doc:3+code).
  Change model IDs and table cells in the skill's config.sh (or ~/.config/herdr-orchestrate/config.sh).
  Account pool (optional): with several accounts it uses those under the caps (5-hour <90%, weekly <95%, Fable <95%),
  earliest weekly reset first. On a limit the account leaves the pool until its "resets …" time and the worker continues
  on another account. Cells you set to Fable fall back to Opus xhigh when no account has Fable headroom.
  ORCH_POOL=0: no pool (the conductor's account). ORCH_ACCOUNT=<account>: pinned to one account.
  Old names: fable=code:4, opus-high=code:2, opus=code:1, sonnet=research:1, opusmax=Fable fallback of code:4 (Opus xhigh)
  Output language: ORCH_LANG=ko|en|auto (auto: Korean if LC_ALL / LC_MESSAGES / LANG starts with ko, else English)
USAGE_EN
}
case "$1" in
  version) echo "herdr-orchestrate orch.sh $ORCH_VERSION ($SKILL_DIR)" ;;
  doctor)
    bash "$SELF" version
    on_off() { [[ $1 == 0 ]] && L 끔 off || L "켬$2" "on$3"; }
    L "플랫폼: $([[ $IS_WIN == 1 ]] && echo '윈도우(Git Bash)' || uname -s) · 파이썬: $PY · 언어: $OL" "platform: $([[ $IS_WIN == 1 ]] && echo 'Windows (Git Bash)' || uname -s) · python: $PY · language: $OL"
    echo "config=$ORCH_CONFIG session=$SESSION root=$ROOT wtroot=$WTROOT base=$BASE test='$TEST_CMD' herdr=$HERDR"
    L "모델: fable=$MODEL_FABLE opus=$MODEL_OPUS sonnet=$MODEL_SONNET mythos=$([[ $ORCH_MYTHOS == 1 ]] && echo "$MODEL_MYTHOS" || echo '안 씀(sec:4→fable)') · 코드모드=$ORCH_CODE_MODE" \
      "models: fable=$MODEL_FABLE opus=$MODEL_OPUS sonnet=$MODEL_SONNET mythos=$([[ $ORCH_MYTHOS == 1 ]] && echo "$MODEL_MYTHOS" || echo 'not used (sec:4→fable)') · codemode=$ORCH_CODE_MODE"
    L "리뷰: $(on_off "$ORCH_REVIEW" "(난이도 $ORCH_REVIEW_MIN 이상)") · verify-law: $(on_off "$ORCH_VERIFY_LAW" "(코딩 과제 난이도 $ORCH_VERIFY_LAW_MIN 이상)")" \
      "review: $(on_off "$ORCH_REVIEW" "" " (difficulty $ORCH_REVIEW_MIN+)") · verify-law: $(on_off "$ORCH_VERIFY_LAW" "" " (coding tasks, difficulty $ORCH_VERIFY_LAW_MIN+)")"
    L "지휘 세션 계정: $CALLER_ACCT${CALLER_DIR:+ ($CALLER_DIR)} · 계정 풀: $([[ $ORCH_POOL == 0 ]] && echo '끔(지휘 세션 계정 하나로 돎)' || echo 켬)${ORCH_ACCOUNT:+ (고정: $ORCH_ACCOUNT)}" \
      "conductor account: $CALLER_ACCT${CALLER_DIR:+ ($CALLER_DIR)} · account pool: $([[ $ORCH_POOL == 0 ]] && echo "off (runs on the conductor's account only)" || echo on)${ORCH_ACCOUNT:+ (pinned: $ORCH_ACCOUNT)}"
    [[ $ORCH_POOL == 0 ]] || pool show
    [[ -x $HERDR ]] || L "문제: herdr 실행 파일을 못 찾음(brew install herdr 또는 https://herdr.dev)" "problem: herdr executable not found (brew install herdr or https://herdr.dev)"
    "$HERDR" session list 2>/dev/null | tr -d '\r' | grep -E "^$SESSION +running" >/dev/null && L "herdr 세션 $SESSION: running" "herdr session $SESSION: running" || L "herdr 세션 $SESSION: 안 떠 있음('orch.sh server'로 띄운다)" "herdr session $SESSION: not running (start it with 'orch.sh server')"
    bash "$SELF" board status
    shim="$ROOT/.orch/bin/orch.sh"
    grep -q "herdr-orchestrate shim" "$shim" 2>/dev/null && L "shim: 정상" "shim: ok" || L "문제: $shim 이 공용 실행기 shim이 아니다(옛 사본). 'orch.sh init $ROOT $SESSION'으로 바꾼다." "problem: $shim is not the shared-runner shim (an old copy). Replace it with 'orch.sh init $ROOT $SESSION'."
    true ;;
  server)
    # 이 프로젝트의 herdr 세션 서버를 띄운다(이미 떠 있으면 그대로). 윈도우에서는 SSH·Claude 셸이 끝날 때 같이 죽지 않게
    # WMI(Win32_Process.Create)로 띄운다. 계정 환경변수(CLAUDE_CONFIG_DIR)는 넘기지 않는다(계정은 일꾼 탭마다 정한다).
    running() { "$HERDR" session list 2>/dev/null | tr -d '\r' | grep -qE "^$SESSION +running"; }
    running && { L "herdr 세션 $SESSION: 이미 running" "herdr session $SESSION: already running"; exit 0; }
    if [[ $IS_WIN == 1 ]]; then
      exe=$(winpath "$HERDR"); [[ $exe == *.exe ]] || exe="$exe.exe"
      powershell.exe -NoProfile -NonInteractive -Command "\$r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{CommandLine=$(ps_q "\"$exe\" --session $SESSION server"); CurrentDirectory=$(ps_q "$(winpath "${ROOT:-$HOME}")")}; exit \$r.ReturnValue" >/dev/null || die "$(L "herdr 서버 시작 실패" "failed to start the herdr server")"
    else
      slog="${TMPDIR:-/tmp}/herdr-server-$SESSION.log"
      # 서브셸 전체의 입출력을 끊는다. 부른 쪽 파이프를 쥐고 있으면 'orch.sh server | …'가 끝나지 않는다.
      ( cd "${ROOT:-$HOME}" || exit 1; exec env -u CLAUDE_CONFIG_DIR nohup "$HERDR" --session "$SESSION" server ) >"$slog" 2>&1 </dev/null &
    fi
    for i in $(seq 1 20); do running && { L "herdr 세션 $SESSION: 시작함 (보기: herdr session attach $SESSION)" "herdr session $SESSION: started (view: herdr session attach $SESSION)"; exit 0; }; sleep 0.5; done
    [[ -n $slog ]] && tail -5 "$slog" >&2
    die "$(L "herdr 세션 $SESSION 이 10초 안에 뜨지 않았다(맥·리눅스는 소켓 경로가 100자를 넘으면 실패한다 — HOME이 너무 긴 경로인지 본다)" "herdr session $SESSION did not come up within 10 seconds (on macOS/Linux it fails when the socket path exceeds 100 characters — check whether HOME is a very long path)")" ;;
  usage)
    if [[ $ORCH_POOL == 0 ]]; then
      L "계정 풀 꺼짐(로그인된 계정이 $ORCH_ACCOUNTS_DIR 에 없음 또는 ORCH_POOL=0). 이 계정 하나로 돈다: $CALLER_ACCT" "account pool off (no logged-in accounts in $ORCH_ACCOUNTS_DIR, or ORCH_POOL=0). Running on this account only: $CALLER_ACCT"
      [[ $2 == refresh ]] || exit 0   # 'usage refresh'면 이 계정 사용량만이라도 읽어 보여 준다
    fi
    [[ $2 == refresh ]] && pool refresh --force; pool show ;;
  init)
    [[ -n $2 && -n $3 ]] || die "$(L "사용법: orch.sh init <프로젝트 루트> <herdr 세션명>" "usage: orch.sh init <project root> <herdr session name>")"
    r=$2 s=$3; r=$(cd "$r" && pwd) || die "$(L "폴더가 없다: $2" "no such directory: $2")"
    mkdir -p "$r/.orch/bin" "$r/.orch/tasks" "$r/.orch/handoff" "$r/.orch/review"
    if [[ ! -f $r/.orch/config.sh ]]; then
      sed -e "s|@SESSION@|$s|" -e "s|@ROOT@|$r|" "$SKILL_DIR/templates/config.sh" > "$r/.orch/config.sh"
      L "만듦: $r/.orch/config.sh (TEST_CMD·REVIEW_FOCUS를 프로젝트에 맞게 고친다)" "created: $r/.orch/config.sh (set TEST_CMD and REVIEW_FOCUS for this project)"
    fi
    if [[ -f $r/.orch/bin/orch.sh ]] && ! grep -q "herdr-orchestrate shim" "$r/.orch/bin/orch.sh"; then
      b="$r/.orch/bin/orch.sh.bak-$(date +%Y%m%d)"; mv "$r/.orch/bin/orch.sh" "$b"; L "옛 orch.sh 보관: $b (테스트 명령 등 프로젝트 고유 값은 config.sh로 옮긴다)" "kept the old orch.sh: $b (move project-specific values such as the test command into config.sh)"
    fi
    # shim에 이 실행기의 스킬 폴더를 적어 둔다(플러그인이 다른 계정 설정 폴더에 깔렸을 때도 찾게). 경로는 셸 따옴표 처리 → sed용 이스케이프
    # LC_ALL=C: 맥 bash 3.2의 printf %q는 한글 등 비ASCII를 바이트마다 \로 끊어 UTF-8 로캘의 BSD sed가 죽는다(두 sed 모두)
    q=$(printf '%q' "$SKILL_DIR" | LC_ALL=C sed 's/[\\&|]/\\&/g')
    [[ -n $q ]] || die "$(L "shim에 적을 실행기 경로를 만들지 못했다($SKILL_DIR)" "could not build the runner path to write into the shim ($SKILL_DIR)")"
    LC_ALL=C sed "s|@SKILL_DIR@|$q|" "$SKILL_DIR/templates/orch.sh" > "$r/.orch/bin/orch.sh" && grep -q '^INIT_DIR=[^ ]' "$r/.orch/bin/orch.sh" \
      || die "$(L "shim을 만들지 못했다($r/.orch/bin/orch.sh)" "could not write the shim ($r/.orch/bin/orch.sh)")"
    chmod +x "$r/.orch/bin/orch.sh"
    # 윈도우 git(core.autocrlf)이 worktree의 .sh를 CRLF로 바꾸면 bash가 깨진다 → .orch 안의 스크립트는 LF로 고정
    [[ -f $r/.orch/.gitattributes ]] || printf '*.sh text eol=lf\n*.md text eol=lf\n' > "$r/.orch/.gitattributes"
    wk="$SKILL_DIR/templates/WORKER.md"; [[ $OL == en && -f $SKILL_DIR/templates/WORKER.en.md ]] && wk="$SKILL_DIR/templates/WORKER.en.md"
    [[ -f $r/.orch/WORKER.md ]] || { cp "$wk" "$r/.orch/WORKER.md"; L "만듦: $r/.orch/WORKER.md (공용 자원·테스트를 채운다)" "created: $r/.orch/WORKER.md (fill in shared resources and tests)"; }
    L "shim 설치: $r/.orch/bin/orch.sh → $SELF" "shim installed: $r/.orch/bin/orch.sh → $SELF" ;;
  wt)
    T=$2; wt="$WTROOT/$T"; mkdir -p "$WTROOT"
    ORCH_LANG=$OL "$PY" "$TRUST_PY" "$WTROOT" "$wt" >&2   # 폴더 신뢰 자동 등록(일꾼 확인창 방지)
    git -C "$ROOT" worktree add -q -b "task/$T" "$wt" "${3:-$BASE}" >&2 && echo "$wt" ;;
  pane)
    # 일꾼마다 탭 하나. 칸 나누기(pane split)는 폰·작은 화면에서 못 봐서 쓰지 않는다.
    ws=$WORKSPACE
    [[ -n $ws ]] || ws=$(hd workspace list | "$PY" -c 'import json,sys;w=json.load(sys.stdin)["result"]["workspaces"];print(w[0]["workspace_id"] if w else "")')
    if [[ -z $ws ]]; then
      hd workspace create --cwd "$2" --label "$SESSION" --no-focus | "$PY" -c 'import json,sys;print(json.load(sys.stdin)["result"]["root_pane"]["pane_id"])'
    else
      hd tab create --workspace "$ws" --cwd "$2" --label "${3:-$(basename "$2")}" | "$PY" -c 'import json,sys;print(json.load(sys.stdin)["result"]["root_pane"]["pane_id"])'
    fi ;;
  worker)
    name=$3 pane=$4 T=$5
    [[ -n $T ]] || die "$(L "사용법: worker <배분> <name> <pane> <TASK>" "usage: worker <allocation> <name> <pane> <TASK>")"
    r=$(resolve "$2" "$T") || exit 2; set -- $r; spec=$1 m=$2 e=$3 cm=$4 alt=$5
    choose
    launch "$pane" "$m" "$e" "$cm" "$WSP" "${ORCH_PROMPT:-Read .orch/WORKER.md, then execute the task in .orch/tasks/$T.md (your task ID is $T). Finish with the handoff note and reply 'DONE $T'.}"
    logm "$T" "$name" "$spec" "$m" "$e" "$cm" "$alt"
    case "$(cut -f2 "$ROOT/.orch/status/$T.txt" 2>/dev/null)" in 수정*|[Ff]ix*) ;; *) board_auto "$T" "$(L "개발 중" developing)" "$m $e · $ACCT" ;; esac
    echo "started $name on $T: $spec → $m $e codemode=$cm $(L 계정 account)=$ACCT$( [[ $alt == 1 ]] && echo " (${ALT_LABEL:-$(L "Fable 대체" "Fable fallback")})")"
    # 이미 한도가 찬 상태면 첫 응답에서 바로 걸린다 → 25초 지켜보고 걸리면 곧바로 대체.
    if [[ $m == fable || $m == mythos ]]; then
      for i in $(seq 1 25); do is_limited "$pane" && { bash "$SELF" fallback "$name" "$pane" "$T" "$spec"; break; }; sleep 1; done
    fi ;;
  watch)
    T=$2 pane=$3 name=$4 mins=${5:-180}; wt="$WTROOT/$T"
    end=$(( $(date +%s) + mins*60 ))
    until committed "$wt" ".orch/handoff/$T.md"; do
      [[ $(date +%s) -gt $end ]] && die "$(L "$T: ${mins}분 안에 인계 커밋이 없다" "$T: no handoff commit within ${mins} minutes")"
      if is_limited "$pane"; then L "orch: $T 한도($LIMIT_KIND) → 다른 계정·모델로 대체" "orch: $T hit a limit ($LIMIT_KIND) → replacing with another account/model" >&2; bash "$SELF" fallback "$name" "$pane" "$T"; fi
      sleep 30
    done
    echo "handoff $T: $(git -C "$wt" log -1 --format='%h %s' -- ".orch/handoff/$T.md")" ;;
  limited) is_limited "$2" ;;
  sweep)
    # 세션의 모든 탭을 훑어 한도에 걸린 일꾼·리뷰어를 대체한다. 일꾼 상태를 확인할 때마다 돌린다.
    n=0
    for p in $(hd pane list 2>/dev/null | "$PY" -c 'import json,sys;[print(p["pane_id"]) for p in json.load(sys.stdin)["result"]["panes"]]'); do
      is_limited "$p" || continue
      cwd=$(hd pane process-info --pane "$p" 2>/dev/null | "$PY" -c 'import json,sys;ps=json.load(sys.stdin)["result"]["process_info"]["foreground_processes"];print(ps[0].get("cwd","") if ps else "")')
      [[ $IS_WIN == 1 ]] && cwd=$(cygpath -u "$cwd" 2>/dev/null || echo "$cwd"); cwd=${cwd%/}
      T=$(basename "$cwd"); [[ $cwd == "$WTROOT/$T" ]] || { L "orch: $p 한도 화면인데 worktree가 아니다($cwd). 직접 본다." "orch: $p shows a limit screen but is not in a worktree ($cwd). Check it yourself." >&2; continue; }
      last=$(grep " $T " "$ROOT/.orch/models.log" 2>/dev/null | tail -1); name=$(echo "$last" | awk '{print $4}')
      if [[ $name == rev-* ]]; then
        mark_limited "$p" "$(log_acct "$T" "$name")" "$LIMIT_KIND"; stop_claude "$p" && ns=$(next_spec review "$LIMIT_KIND") && bash "$SELF" review-claude "$T" "$p" "$cwd" "$ns"
      else
        bash "$SELF" fallback "${name:-w-$(lower "$T")}" "$p" "$T"
      fi
      n=$((n+1))
    done
    L "sweep: 한도 대체 ${n}건" "sweep: replaced $n limited worker(s)" ;;
  fallback)
    name=$2 pane=$3 T=$4 spec=$5
    # 배분을 안 주면 이 과제를 마지막으로 띄운 배분을 기록에서 찾는다.
    [[ -n $spec ]] || spec=$(grep " $T $name 배분=" "$ROOT/.orch/models.log" 2>/dev/null | tail -1 | sed -E 's/.*배분=([^ ]+).*/\1/')
    spec=${spec:-code:4}; spec=${spec%!alt}
    is_limited "$pane"; kind=${LIMIT_KIND:-fable}
    lacct=$(log_acct "$T" "$name")
    mark_limited "$pane" "$lacct" "$kind"
    stop_claude "$pane" || exit 1
    ns=$(next_spec "$spec" "$kind" "$lacct") || exit 1
    ORCH_PROMPT="Read .orch/WORKER.md, then continue task $T in .orch/tasks/$T.md (your task ID is $T). The previous worker on this task stopped at a usage limit: check git log and git status in this worktree first, keep its committed and uncommitted work if it is sound, and finish the task. Finish with the handoff note and reply 'DONE $T'." \
      bash "$SELF" worker "$ns" "$name" "$pane" "$T" ;;
  review-claude)
    T=$2 pane=$3 wt=$4 spec=${5:-review} base=${6:-$BASE}
    review_on "$T" || { L "VERDICT: SKIPPED ($POLICY_WHY) — 리뷰어를 띄우지 않았다. 지휘자가 인계·테스트를 보고 병합한다." "VERDICT: SKIPPED ($POLICY_WHY) — no reviewer launched. The conductor checks the handoff and tests, then merges."; exit 0; }
    r=$(resolve "$spec" "$T") || exit 2; set -- $r; m=$2 e=$3 alt=$5
    choose
    mkdir -p "$wt/.orch/review"
    rbase=$(git -C "$wt" rev-parse HEAD 2>/dev/null)   # 이 리뷰 뒤의 커밋만 센다(2라운드에 옛 리뷰 커밋을 보고 바로 끝나지 않게)
    launch "$pane" "$m" "$e" "$([[ $ORCH_CODE_MODE == 1 ]] && echo 1 || echo 0)" "$RSP" "$(review_prompt "$T" "$base")"   # 리뷰어도 코드모드(테스트 실행·코드 확인)
    logm "$T" "rev-$(lower "$T")" "$spec" "$m" "$e" 1 "$alt"
    board_auto "$T" "$(L "검증자 검토" "verifier review")" "$m $e · $ACCT"
    echo "review started on $T: $spec → $m $e $(L 계정 account)=$ACCT base $base"
    [[ $REVIEW_WAIT == 1 ]] || exit 0
    end=$(( $(date +%s) + REVIEW_MIN*60 ))
    until git -C "$wt" log -1 --format=%s "$rbase..HEAD" -- ".orch/review/$T.md" 2>/dev/null | grep -q "^review: $T"; do
      if is_limited "$pane"; then   # 리뷰 중 한도 → 다른 계정(없으면 Opus xhigh)으로 다시 리뷰
        mark_limited "$pane" "$ACCT" "$LIMIT_KIND"; stop_claude "$pane" || exit 1
        ns=$(next_spec review "$LIMIT_KIND") || exit 1
        exec bash "$SELF" review-claude "$T" "$pane" "$wt" "$ns" "$base"
      fi
      [[ $(date +%s) -gt $end ]] && die "$(L "$T 리뷰가 ${REVIEW_MIN}분 안에 커밋되지 않았다" "$T review was not committed within ${REVIEW_MIN} minutes")"
      sleep 15
    done
    cat "$wt/.orch/review/$T.md"
    bash "$SELF" exit "$pane" ;;
  handoff)
    T=$2; wt="$WTROOT/$T"
    # pane·name을 주면 확인할 때 한도도 본다(걸렸으면 바로 대체).
    [[ -n $3 ]] && is_limited "$3" && { L "orch: $T 한도($LIMIT_KIND) → 다른 계정·모델로 대체" "orch: $T hit a limit ($LIMIT_KIND) → replacing with another account/model" >&2; bash "$SELF" fallback "${4:-w-$(lower "$T")}" "$3" "$T"; }
    [[ -n $(git -C "$wt" log --oneline -1 -- ".orch/handoff/$T.md" ".orch/review/$T.md" 2>/dev/null) ]] || exit 1
    cat "$wt/.orch/handoff/$T.md" "$wt/.orch/review/$T.md" 2>/dev/null; true ;;
  policy)
    T=$2
    if review_on "$T"; then echo "review=on"; else echo "review=off ($POLICY_WHY)"; fi
    if verify_on "$T"; then echo "verify_law=on"; else echo "verify_law=off ($POLICY_WHY)"; fi ;;
  config)
    # 리뷰·verify-law 켜고 끄기. 기본은 사용자 설정(~/.config/herdr-orchestrate/config.sh, 모든 프로젝트),
    # --project면 이 프로젝트의 .orch/config.sh. 값은 KEY=VALUE 줄로 쓰고, 같은 키가 있으면 그 줄을 바꾼다.
    shift; scope=user; args=()
    for a in "$@"; do [[ $a == --project ]] && scope=project || args+=("$a"); done
    if [[ $scope == project ]]; then
      [[ -f $ORCH_CONFIG ]] || die "$(L "프로젝트 설정이 없다($ORCH_CONFIG). 프로젝트 폴더에서 부르거나 'orch.sh init' 먼저." "no project config ($ORCH_CONFIG). Run this from the project folder, or run 'orch.sh init' first.")"
      file=$ORCH_CONFIG
    else file=$USER_CONFIG; fi
    what=${args[0]:-show} val=${args[1]:-}
    case "$what" in review) k=ORCH_REVIEW ;; verify|verify-law|verify_law) k=ORCH_VERIFY_LAW ;; lang|language) k=ORCH_LANG ;; show|status|"") k= ;;
      *) die "$(L "사용법: orch.sh config [show | review on|off|1-4 | verify on|off|1-4 | lang ko|en|auto] [--project]" "usage: orch.sh config [show | review on|off|1-4 | verify on|off|1-4 | lang ko|en|auto] [--project]")" ;; esac
    if [[ $k == ORCH_LANG ]]; then
      case "$val" in ko|en|auto) kv="$k=$val" ;;
        *) die "$(L "언어 값은 ko, en, auto(LC_ALL·LC_MESSAGES·LANG로 판정)" "language must be ko, en or auto (decided from LC_ALL / LC_MESSAGES / LANG)")" ;; esac
    elif [[ -n $k ]]; then
      case "$val" in
        on) kv="$k=1" ;; off) kv="$k=0" ;;
        [1-4]) kv="$k=1 ${k}_MIN=$val" ;;
        *) die "$(L "값은 on, off, 또는 난이도 1~4(그 난이도 이상만 켬)" "value must be on, off, or a difficulty 1-4 (on for that difficulty and above)")" ;;
      esac
    fi
    if [[ -n $k ]]; then
      mkdir -p "$(dirname "$file")"; touch "$file"
      [[ $k == ORCH_LANG ]] && { ORCH_LANG=$val; orch_lang; }   # 저장 알림·주석은 새 언어로(환경변수 ORCH_LANG이 있으면 그것)
      set_kv "$file" $kv
      L "저장: $kv → $file" "saved: $kv → $file"
    fi
    # 새로 읽어 실제로 적용되는 값을 보여 준다(프로젝트 설정이 사용자 설정을 덮을 수 있다)
    bash "$SELF" config-show ;;
  config-show)
    on_off() { [[ $1 == 0 ]] && L 끔 off || L "켬$2" "on$3"; }
    L "리뷰어:     $(on_off "$ORCH_REVIEW" " — 난이도 $ORCH_REVIEW_MIN 이상 과제")" "Reviewer:   $(on_off "$ORCH_REVIEW" "" " — tasks at difficulty $ORCH_REVIEW_MIN+")"
    L "verify-law: $(on_off "$ORCH_VERIFY_LAW" " — 코딩 과제($ORCH_VERIFY_LAW_CATS) 난이도 $ORCH_VERIFY_LAW_MIN 이상")" "verify-law: $(on_off "$ORCH_VERIFY_LAW" "" " — coding tasks ($ORCH_VERIFY_LAW_CATS) at difficulty $ORCH_VERIFY_LAW_MIN+")"
    if [[ -n $_ORCH_LANG_ENV ]]; then lw=$(L "환경변수 ORCH_LANG=$_ORCH_LANG_ENV" "environment ORCH_LANG=$_ORCH_LANG_ENV")
    elif [[ $ORCH_LANG == ko || $ORCH_LANG == en ]]; then lw=; else lw=$(L "auto — 로캘로 판정" "auto — from the locale"); fi
    L "언어:       $OL${lw:+ ($lw)}" "Language:   $OL${lw:+ ($lw)}"
    L "(설정 파일: 사용자 $USER_CONFIG$([[ -f $ORCH_CONFIG ]] && echo ", 프로젝트 $ORCH_CONFIG(우선)"))" "(config files: user $USER_CONFIG$([[ -f $ORCH_CONFIG ]] && echo ", project $ORCH_CONFIG (takes precedence)"))" ;;
  board)
    # 과제 현황판: board [status] | init | build | off
    case "${2:-status}" in
      status)
        if board_on; then L "현황판: 켬 · $(board_url)" "task board: on · $(board_url)"; ! share_on || L "공유용 판: 켬($BOARD_SHARE) · $(share_url)" "shareable page: on ($BOARD_SHARE) · $(share_url)"
        elif [[ $BOARD == off || $BOARD == 0 ]]; then L "현황판: 끔(사용자가 원하지 않음 — 다시 묻지 않는다)" "task board: off (the user declined — don't ask again)"
        elif [[ -f $ROOT/.orch/bin/task_dashboard.py ]]; then L "현황판: 이 프로젝트 전용 판이 따로 있다(.orch/bin/task_dashboard.py) — 묻지 않는다" "task board: this project has its own board (.orch/bin/task_dashboard.py) — don't ask"
        else L "현황판: 아직 안 정함 → 사용자에게 '과제 현황판도 같이 만들까?' 묻고 'board init' 또는 'board off'" "task board: not decided yet → ask the user 'Do you want a task board too?', then 'board init' or 'board off'"; fi ;;
      init)
        set_kv "$ORCH_CONFIG" BOARD=on; BOARD=on
        mkdir -p "$BOARD_OUT" "$ROOT/.orch/status"; [[ -f $ROOT/.orch/status/.gitignore ]] || echo '*' > "$ROOT/.orch/status/.gitignore"
        board_build || die "$(L "현황판 만들기 실패" "failed to build the task board")"
        board_links
        board_schedule on
        L "보는 곳: $(board_url)" "open: $(board_url)" ;;
      build) board_build ;;
      share)
        case "${3:-status}" in
          status) if share_on; then L "공유용 판: 켬($BOARD_SHARE) · $(share_url)" "shareable page: on ($BOARD_SHARE) · $(share_url)"; else L "공유용 판: 끔" "shareable page: off"; fi ;;
          on|only)
            board_on || die "$(L "현황판이 꺼져 있다. 먼저 'orch.sh board init'" "the task board is off. Run 'orch.sh board init' first")"
            [[ $BOARD_SHARE_OUT != "$BOARD_OUT" ]] || die "$(L "BOARD_SHARE_OUT이 전체 판 폴더와 같다. 다른 폴더로 정한다" "BOARD_SHARE_OUT is the same folder as the full board. Use a different folder")"
            set_kv "$ORCH_CONFIG" BOARD_SHARE="$3"; BOARD_SHARE=$3
            board_build || die "$(L "현황판 만들기 실패" "failed to build the task board")"
            board_links
            L "공유할 곳: $(share_url)" "share: $(share_url)" ;;
          off)
            set_kv "$ORCH_CONFIG" BOARD_SHARE=off; BOARD_SHARE=off
            rm -f "$BOARD_SHARE_OUT/index.html"; board_links
            L "공유용 판 끔(만든 파일도 지움)" "shareable page off (the built file is removed)" ;;
          *) die "$(L "사용법: orch.sh board share [on|only|off]" "usage: orch.sh board share [on|only|off]")" ;;
        esac ;;
      off)
        set_kv "$ORCH_CONFIG" BOARD=off; BOARD=off
        board_schedule off
        board_links
        L "현황판 끔(BOARD=off → $ORCH_CONFIG). 만든 파일은 $BOARD_OUT 에 그대로 둔다." "task board off (BOARD=off → $ORCH_CONFIG). Files already built stay in $BOARD_OUT." ;;
      *) die "$(L "사용법: orch.sh board [status|init|build|share|off]" "usage: orch.sh board [status|init|build|share|off]")" ;;
    esac ;;
  stage)
    # 과제 단계를 현황판에 적는다: stage <TASK> <단계> [누가]. 합침이면 적은 단계를 지운다(합친 기록은 git에서 읽는다).
    # 영어 단계(developing · fixing · tester check · verifier review · waiting — <reason> · merged)도 받는다. 적힌 글은 그대로 둔다.
    T=$2 ST=$3 WHO=${4:-} MERGE=0
    [[ -n $T && -n $ST ]] || die "$(L "사용법: orch.sh stage <TASK> <단계> [누가]" "usage: orch.sh stage <TASK> <stage> [who]")"
    case "$ST" in
      개발*|수정*|테스터*|검증*|검토*|대기*) ;;
      [Dd]evelop*|[Ff]ix*|[Tt]ester*|[Vv]erif*|[Rr]eview*|[Ww]aiting*) ;;
      합침*|[Ll]anded*|[Mm]erged*) MERGE=1; ST=$(L 합침 merged) ;;
      *) die "$(L "단계는 '개발 중 · 수정 중 · 테스터 확인 · 검증자 검토 · 대기 — <까닭> · 합침' 중 하나로 시작한다(영어 단계도 된다: developing · fixing · tester check · verifier review · waiting — <reason> · merged. 받은 값: $ST)" "a stage must start with one of: developing · fixing · tester check · verifier review · waiting — <reason> · merged (Korean stage names also work; got: $ST)")" ;;
    esac
    D="$ROOT/.orch/status"; mkdir -p "$D"; [[ -f $D/.gitignore ]] || echo '*' > "$D/.gitignore"
    if [[ $MERGE == 1 ]]; then rm -f "$D/$T.txt"; else printf '%s\t%s\t%s\n' "$(date '+%m-%d %H:%M')" "$ST" "$WHO" > "$D/$T.txt"; fi
    [[ -f $BOARD_OUT/index.html ]] || board_on && board_build >/dev/null 2>&1
    echo "stage $T: $ST" ;;
  models) [[ -n $2 ]] && grep " $2 " "$ROOT/.orch/models.log" || cat "$ROOT/.orch/models.log" 2>/dev/null ;;
  which) T=$3; r=$(resolve "$2" "$T") || exit 2; set -- $r; spec=$1 m=$2 e=$3 cm=$4 alt=$5; choose
    L "배분=$spec → $(model_id "$m") --effort $e codemode=$cm 계정=$ACCT$( [[ $alt == 1 ]] && echo " (${ALT_LABEL:-Fable 대체})")" "allocation=$spec → $(model_id "$m") --effort $e codemode=$cm account=$ACCT$( [[ $alt == 1 ]] && echo " (${ALT_LABEL:-Fable fallback})")" ;;
  review)
    T=$2 pane=$3 wt=$4; name="rev-$(lower "$T")"
    review_on "$T" || { L "VERDICT: SKIPPED ($POLICY_WHY) — 리뷰어를 띄우지 않았다." "VERDICT: SKIPPED ($POLICY_WHY) — no reviewer launched."; exit 0; }
    mkdir -p "$wt/.orch/review"
    hd agent start "$name" --kind codex --pane "$pane" --timeout 60000 -- -m "$CODEX_MODEL" -c model_reasoning_effort=high -c check_for_update_on_startup=false -s workspace-write -a never -c "projects.\"$wt\".trust_level=\"trusted\"" >/dev/null || exit 1
    board_auto "$T" "$(L "검증자 검토" "verifier review")" "codex $CODEX_MODEL"
    hd agent prompt "$name" "You are an unattended reviewer. Do not modify code; only write your review file. $(review_prompt "$T")" --wait --timeout 1500000 >/dev/null
    cat "$wt/.orch/review/$T.md"
    bash "$SELF" exit "$pane" ;;
  wait)
    hd agent wait "$2" --timeout "${3:-1800000}" | "$PY" -c 'import json,sys;d=json.load(sys.stdin);print(d.get("result",{}).get("agent",{}).get("agent_status",d))' ;;
  exit) stop_claude "$2" ;;
  merge)
    # worktree 삭제가 막히면(도커가 만든 root 파일 등) config.sh의 wt_force_rm <경로>로 지우고 prune한다.
    T=$2; git -C "$ROOT" merge --no-ff -q "task/$T" -m "merge task/$T" || exit 1
    git -C "$ROOT" worktree remove "$WTROOT/$T" 2>/dev/null || {
      if declare -f wt_force_rm >/dev/null; then wt_force_rm "$WTROOT/$T"; else rm -rf "$WTROOT/$T" 2>/dev/null; fi
      git -C "$ROOT" worktree prune
      [[ -d $WTROOT/$T ]] && L "orch: $WTROOT/$T 폴더가 남았다. 그 폴더를 연 탭(셸)이 있으면 지워지지 않는다(특히 윈도우). 탭을 닫고 지운다: rm -rf '$WTROOT/$T'" "orch: $WTROOT/$T is still there. It can't be removed while a tab (shell) has it open (especially on Windows). Close the tab, then: rm -rf '$WTROOT/$T'" >&2; }
    git -C "$ROOT" branch -d "task/$T" && { board_auto "$T" "$(L 합침 merged)"; echo "merged $T"; } ;;
  *) if [[ $OL == en ]]; then usage_en; else sed -n '2,46p' "$SELF"; fi ;;
esac
