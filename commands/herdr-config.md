---
description: herdr-orchestrate 리뷰어·verify-law 켜고 끄기, 출력 언어 (예: review off, verify 4, lang en, status, --project)
argument-hint: "[status | review on|off|1-4 | verify on|off|1-4 | lang ko|en|auto] [--project]"
---

herdr-orchestrate의 리뷰·검증 설정을 바꾸거나 보여 준다. 요청: `$ARGUMENTS`

1. 요청을 아래 형식 하나로 바꾼다. 한국어나 자연어로 와도 뜻대로 바꾼다.
   - 상태 보기: `status` (인자가 없을 때도)
   - 리뷰어: `review on` | `review off` | `review <1-4>` (그 난이도 이상 과제만 리뷰)
   - verify-law(코딩 과제의 검증자·비판자·테스터): `verify on` | `verify off` | `verify <1-4>`
   - 출력 언어(설치 질문·현황판·단계 이름·orch.sh 안내): `lang ko` | `lang en` | `lang auto` (예: "영어로", "switch to English" → `lang en`)
   - 이 프로젝트에만 적용: 끝에 `--project` (예: "이 프로젝트만", "여기만")
   - 예: "리뷰 꺼" → `review off`, "검증은 4만" → `verify 4`, "이 프로젝트 리뷰 3 이상만" → `review 3 --project`
2. Bash로 한 번 실행한다(현재 작업 폴더에서). 플러그인으로 깔았으면 첫 경로의 실행기를, 아니면 `./install.sh` 설치본을 쓴다:
   `S="${CLAUDE_PLUGIN_ROOT}/skills/herdr-orchestrate"; [ -f "$S/bin/orch.sh" ] || S="$HOME/.claude/skills/herdr-orchestrate"; bash "$S/bin/orch.sh" config <위에서 만든 인자>`
3. 출력의 "리뷰어:", "verify-law:", "언어:" 줄(영어 출력이면 "Reviewer:", "verify-law:", "Language:")을 그대로 보여 주고 한 줄로 무엇이 바뀌었는지 말한다. 다른 파일은 고치지 않는다.
   뜻을 알 수 없으면 실행하지 말고 위 형식을 짧게 안내한다.
