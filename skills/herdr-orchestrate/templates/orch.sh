#!/usr/bin/env bash
# herdr-orchestrate shim. 로직은 스킬의 공용 실행기 하나에만 있다 — 이 파일을 고치지 말고 스킬을 고친다.
# 프로젝트 고유 값(세션명·경로·테스트 명령)은 옆의 ../config.sh에 둔다. 사용법: orch.sh help
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export ORCH_CONFIG="${ORCH_CONFIG:-$here/../config.sh}"
for d in "${HERDR_ORCH_HOME:-}" "$HOME/.claude/skills/herdr-orchestrate" "${CLAUDE_CONFIG_DIR:-/nonexistent}/skills/herdr-orchestrate"; do
  [[ -n $d && -f $d/bin/orch.sh ]] && exec bash "$d/bin/orch.sh" "$@"   # bash로: 복사·동기화로 실행 비트가 빠져도 돈다
done
echo "orch: 이 기기에 herdr-orchestrate 스킬이 없다(~/.claude/skills/herdr-orchestrate). install.sh로 설치한다." >&2; exit 1
