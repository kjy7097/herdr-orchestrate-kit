#!/usr/bin/env bash
# herdr-orchestrate-kit 제거: 스킬 두 개(herdr-orchestrate, verify-law)와 /herdr-config 명령을 뺀다.
# 지우지 않고 ~/.claude/skill-backups/<스킬>.removed-<날짜>로 옮긴다(되돌리기 쉽게). 여러 번 돌려도 된다.
#
#   ./uninstall.sh            # 스킬만 제거
#   ./uninstall.sh --purge    # 스킬 + 사용자 설정(~/.config/herdr-orchestrate) + 계정 풀 상태(~/.claude/orch-state)도 제거
#
# herdr 자체는 지우지 않는다(다른 곳에서 쓸 수 있다). 지우려면: brew uninstall herdr  (또는 ~/.local/bin/herdr 삭제)
# 프로젝트마다 만든 .orch 폴더도 건드리지 않는다.
set -euo pipefail

SKILLS_DIR=${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}
BACKUP_DIR=$HOME/.claude/skill-backups
PURGE=0
for a in "$@"; do
  case "$a" in
    --purge) PURGE=1 ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "모르는 옵션: $a" >&2; exit 2 ;;
  esac
done

stamp=$(date +%Y%m%d-%H%M%S)
for s in herdr-orchestrate verify-law; do
  d="$SKILLS_DIR/$s"
  if [[ -e $d || -L $d ]]; then
    mkdir -p "$BACKUP_DIR"
    mv "$d" "$BACKUP_DIR/$s.removed-$stamp"
    echo "제거: $d → $BACKUP_DIR/$s.removed-$stamp"
  else
    echo "없음: $d"
  fi
done

c="${CLAUDE_COMMANDS_DIR:-$HOME/.claude/commands}/herdr-config.md"
if [[ -f $c ]]; then mkdir -p "$BACKUP_DIR"; mv "$c" "$BACKUP_DIR/herdr-config.md.removed-$stamp"; echo "제거: $c"; fi

# 과제 현황판 주기 갱신(스킬이 없으면 실패만 되풀이한다): 맥 launchd, 리눅스 crontab. 만든 판 파일은 프로젝트에 남는다.
for pl in "$HOME"/Library/LaunchAgents/herdr-orchestrate.board.*.plist; do
  [[ -f $pl ]] || continue
  launchctl bootout "gui/$(id -u)/$(basename "$pl" .plist)" 2>/dev/null || true
  rm -f "$pl"; echo "현황판 주기 갱신 해제: $(basename "$pl" .plist)"
done
if command -v crontab >/dev/null 2>&1 && crontab -l 2>/dev/null | grep -q '# herdr-orchestrate.board.'; then
  rest=$(crontab -l 2>/dev/null | grep -v '# herdr-orchestrate.board.' || true)
  if [[ -n $rest ]]; then printf '%s\n' "$rest" | crontab -; else crontab -r 2>/dev/null || true; fi
  echo "현황판 주기 갱신 해제: crontab"
fi

if [[ $PURGE == 1 ]]; then
  prev="$HOME/.claude/orch-state/statusline-prev.json"
  if [[ -f $prev ]]; then
    mkdir -p "$BACKUP_DIR"; cp "$prev" "$BACKUP_DIR/statusline-prev.json"
    echo "상태줄을 등록했었다면 settings.json의 statusLine은 직접 되돌린다(이전 값: $BACKUP_DIR/statusline-prev.json)."
  fi
  for d in "$HOME/.config/herdr-orchestrate" "$HOME/.claude/orch-state" "$HOME/.claude/orch-probe"; do
    if [[ -e $d ]]; then rm -rf "$d"; echo "삭제: $d"; fi
  done
fi
echo "완료. 백업을 지우려면: rm -rf $BACKUP_DIR"
