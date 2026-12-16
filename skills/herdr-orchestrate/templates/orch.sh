#!/usr/bin/env bash
# herdr-orchestrate shim. 로직은 스킬의 공용 실행기 하나에만 있다 — 이 파일을 고치지 말고 스킬을 고친다.
# 프로젝트 고유 값(세션명·경로·테스트 명령)은 옆의 ../config.sh에 둔다. 사용법: orch.sh help
# 실행기 찾는 순서: $HERDR_ORCH_HOME → ./install.sh 설치(~/.claude/skills) → Claude Code 플러그인 → 'orch.sh init'을 돌린 실행기.
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export ORCH_CONFIG="${ORCH_CONFIG:-$here/../config.sh}"
INIT_DIR=@SKILL_DIR@   # 'orch.sh init'이 채운다
# 플러그인은 <plugins>/cache/<마켓>/herdr-orchestrate-kit/<버전>/skills/herdr-orchestrate 에 깔린다. 업데이트하면 버전 폴더가 바뀌고
# 옛 폴더에는 .orphaned_at 표시가 붙었다가 며칠 뒤 지워진다 → 표시 없는 버전 중 가장 최근 것을 쓴다(init 때 경로를 그대로 믿지 않는다).
orphan() { case $1 in */herdr-orchestrate-kit/*/skills/herdr-orchestrate) [[ -e ${1%/skills/herdr-orchestrate}/.orphaned_at ]] ;; *) false ;; esac; }
plugin_dir() {
  local roots=() r d best=
  case $INIT_DIR in */herdr-orchestrate-kit/*/skills/herdr-orchestrate) roots+=("${INIT_DIR%/*/skills/herdr-orchestrate}") ;; esac
  [[ -n ${CLAUDE_CODE_PLUGIN_CACHE_DIR:-} ]] && roots+=("$CLAUDE_CODE_PLUGIN_CACHE_DIR"/cache/*/herdr-orchestrate-kit)
  [[ -n ${CLAUDE_CONFIG_DIR:-} ]] && roots+=("$CLAUDE_CONFIG_DIR"/plugins/cache/*/herdr-orchestrate-kit)
  roots+=("$HOME"/.claude/plugins/cache/*/herdr-orchestrate-kit)
  for r in "${roots[@]}"; do
    for d in "$r"/*/skills/herdr-orchestrate; do
      [[ -f $d/bin/orch.sh ]] && ! orphan "$d" || continue
      [[ -z $best || $d -nt $best ]] && best=$d
    done
  done
  echo "$best"; }
for d in "${HERDR_ORCH_HOME:-}" "$HOME/.claude/skills/herdr-orchestrate" "${CLAUDE_CONFIG_DIR:-/nonexistent}/skills/herdr-orchestrate" "$(plugin_dir)" "$INIT_DIR"; do
  [[ -n $d && -f $d/bin/orch.sh ]] && ! orphan "$d" && exec bash "$d/bin/orch.sh" "$@"   # bash로: 복사·동기화로 실행 비트가 빠져도 돈다
done
# 못 찾음: 다시 설치한 뒤 init으로 이 shim을 바꾸라고 알린다(ORCH_LANG → 설정 파일 → 로캘 순서로 언어를 고른다)
lang=${ORCH_LANG:-$(sed -n "s/^[[:space:]]*ORCH_LANG=[\"']*\([a-z]*\).*/\1/p" "${HERDR_ORCH_USER_CONFIG:-$HOME/.config/herdr-orchestrate/config.sh}" "$ORCH_CONFIG" 2>/dev/null | tail -1)}
case $lang in ko|en) ;; *) case ${LC_ALL:-${LC_MESSAGES:-${LANG:-}}} in ko*) lang=ko ;; *) lang=en ;; esac ;; esac
root=$(cd "$here/../.." && pwd); ses=$(sed -n 's/^SESSION=\([^[:space:]#]*\).*/\1/p' "$ORCH_CONFIG" 2>/dev/null | head -1)
if [[ $lang == ko ]]; then
  echo "orch: herdr-orchestrate 실행기를 못 찾았다(~/.claude/skills/herdr-orchestrate, Claude Code 플러그인 herdr-orchestrate-kit, $INIT_DIR)." >&2
  echo "      플러그인(/plugin install herdr-orchestrate-kit@herdr-orchestrate-kit)이나 install.sh로 설치한 뒤, 그 스킬 폴더에서 'bash <스킬 폴더>/bin/orch.sh init $root ${ses:-<세션명>}'을 돌려 이 shim을 바꾼다." >&2
else
  echo "orch: cannot find the herdr-orchestrate runner (~/.claude/skills/herdr-orchestrate, Claude Code plugin herdr-orchestrate-kit, $INIT_DIR)." >&2
  echo "      Install it (/plugin install herdr-orchestrate-kit@herdr-orchestrate-kit, or install.sh), then run 'bash <skill folder>/bin/orch.sh init $root ${ses:-<session>}' to refresh this shim." >&2
fi
exit 1
