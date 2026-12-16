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
# 출력 언어: ORCH_LANG 환경변수 → 사용자 설정의 ORCH_LANG → LC_ALL·LC_MESSAGES·LANG(ko로 시작하면 한국어)
IL=${ORCH_LANG:-}
[[ $IL == ko || $IL == en ]] || IL=$(sed -nE "s/^[[:space:]]*(export[[:space:]]+)?ORCH_LANG=[\"']?([a-z]+).*/\2/p" "$HOME/.config/herdr-orchestrate/config.sh" 2>/dev/null | tail -1 || true)
if [[ $IL != ko && $IL != en ]]; then
  case "$(echo "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" | cut -c1-2 | tr 'KO' 'ko')" in ko) IL=ko ;; *) IL=en ;; esac
fi
L() { if [[ $IL == en ]]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi; }   # L "한국어" "English"
PURGE=0
for a in "$@"; do
  case "$a" in
    --purge) PURGE=1 ;;
    -h|--help)
      if [[ $IL == en ]]; then cat <<'EOF'
herdr-orchestrate-kit uninstaller: removes the two skills (herdr-orchestrate, verify-law) and the /herdr-config command.
Nothing is deleted: they are moved to ~/.claude/skill-backups/<skill>.removed-<date> (easy to restore). Safe to run again.

  ./uninstall.sh            # remove the skills only
  ./uninstall.sh --purge    # also remove user settings (~/.config/herdr-orchestrate) and account pool state (~/.claude/orch-state)

herdr itself is not removed (other tools may use it). To remove it: brew uninstall herdr  (or delete ~/.local/bin/herdr)
The .orch folders in your projects are not touched.
EOF
      else sed -n '2,9p' "$0"; fi
      exit 0 ;;
    *) L "모르는 옵션: $a" "unknown option: $a" >&2; exit 2 ;;
  esac
done

stamp=$(date +%Y%m%d-%H%M%S)
for s in herdr-orchestrate verify-law; do
  d="$SKILLS_DIR/$s"
  if [[ -e $d || -L $d ]]; then
    mkdir -p "$BACKUP_DIR"
    mv "$d" "$BACKUP_DIR/$s.removed-$stamp"
    L "제거: $d → $BACKUP_DIR/$s.removed-$stamp" "removed: $d → $BACKUP_DIR/$s.removed-$stamp"
  else
    L "없음: $d" "not found: $d"
  fi
done

c="${CLAUDE_COMMANDS_DIR:-$HOME/.claude/commands}/herdr-config.md"
if [[ -f $c ]]; then mkdir -p "$BACKUP_DIR"; mv "$c" "$BACKUP_DIR/herdr-config.md.removed-$stamp"; L "제거: $c" "removed: $c"; fi

# 과제 현황판 주기 갱신(스킬이 없으면 실패만 되풀이한다): 맥 launchd, 리눅스 crontab. 만든 판 파일은 프로젝트에 남는다.
for pl in "$HOME"/Library/LaunchAgents/herdr-orchestrate.board.*.plist; do
  [[ -f $pl ]] || continue
  launchctl bootout "gui/$(id -u)/$(basename "$pl" .plist)" 2>/dev/null || true
  rm -f "$pl"; L "현황판 주기 갱신 해제: $(basename "$pl" .plist)" "task board refresh removed: $(basename "$pl" .plist)"
done
if command -v crontab >/dev/null 2>&1 && crontab -l 2>/dev/null | grep -q '# herdr-orchestrate.board.'; then
  rest=$(crontab -l 2>/dev/null | grep -v '# herdr-orchestrate.board.' || true)
  if [[ -n $rest ]]; then printf '%s\n' "$rest" | crontab -; else crontab -r 2>/dev/null || true; fi
  L "현황판 주기 갱신 해제: crontab" "task board refresh removed: crontab"
fi

if [[ $PURGE == 1 ]]; then
  prev="$HOME/.claude/orch-state/statusline-prev.json"
  if [[ -f $prev ]]; then
    mkdir -p "$BACKUP_DIR"; cp "$prev" "$BACKUP_DIR/statusline-prev.json"
    L "상태줄을 등록했었다면 settings.json의 statusLine은 직접 되돌린다(이전 값: $BACKUP_DIR/statusline-prev.json)." "If you registered the status line, restore statusLine in settings.json yourself (previous value: $BACKUP_DIR/statusline-prev.json)."
  fi
  for d in "$HOME/.config/herdr-orchestrate" "$HOME/.claude/orch-state" "$HOME/.claude/orch-probe"; do
    if [[ -e $d ]]; then rm -rf "$d"; L "삭제: $d" "deleted: $d"; fi
  done
fi
L "완료. 백업을 지우려면: rm -rf $BACKUP_DIR" "Done. To delete the backups: rm -rf $BACKUP_DIR"
L "Claude Code 플러그인으로 깔았다면 이 스크립트가 아니라 Claude Code에서 지운다: /plugin uninstall herdr-orchestrate-kit@herdr-orchestrate-kit" "If you installed the Claude Code plugin, remove it from Claude Code instead: /plugin uninstall herdr-orchestrate-kit@herdr-orchestrate-kit"
