---
name: herdr-orchestrate
description: Herdr로 여러 Claude 일꾼을 병렬로 돌려 프로젝트를 구현하는 지휘자 운영법 — 과제마다 카테고리(code·doc·ppt·research)×난이도(1~4)를 정하면 공용 실행기 orch.sh가 모델·effort를 고른다(코딩 1 Opus medium … 4 Opus xhigh, 리뷰 Opus xhigh, 보안 전용 sec:4는 Mythos, Max effort 안 씀. 모델 ID·배분표는 config.sh로 바꿀 수 있음). 선택 기능 계정 풀: 계정이 여러 개면 계정별 5시간·주간·Fable 한도를 읽어 여유 있는 계정으로 일꾼을 배치하고, 한도에 걸리면 다른 계정으로 옮긴다. 코딩 일꾼은 코드모드, 일꾼마다 새 탭, 독립 과제를 worktree 하나씩 병렬 실행, 인계·리뷰·병합 절차, 과제 현황판(시작할 때 물어 만들고 단계마다 자동 갱신), 막히는 지점. 트리거 — "herdr로 해", "herdr 오케스트레이션", "일꾼 띄워", "병렬로 돌려", "fable/opus/sonnet 나눠서", 승인된 계획을 여러 과제로 나눠 구현할 때. 사용자가 말하지 않아도, 서로 독립인 실질 과제가 2개 이상이고 하나하나 10분 넘게 걸리면(여러 곳 자료 조사·비교, 여러 장 문서 작성, 여러 기능 구현) 기본 백그라운드 에이전트 대신 이 스킬로 스스로 돌린다.
---

# Herdr 오케스트레이션 (지휘자용)

나는 지휘자다. 계획·과제 분할·설계 문서와 데이터 계약·지시서·검증·병합·사용자 보고만 하고, 구현은 Herdr 탭의 일꾼에게 맡긴다. 한두 줄 수정과 병합 충돌 정리만 직접 한다.

**지휘를 시작하거나 재개할 때마다 이 SKILL.md를 다시 읽는다.** 세션은 시작할 때 읽은 스킬 내용을 계속 들고 있어서, 오래 켜 둔 세션은 옛 규칙으로 지휘하게 된다.

아래에서 `$S`는 이 스킬 폴더 `${CLAUDE_SKILL_DIR}`다(스킬을 불러올 때 나오는 "Base directory for this skill" 경로와 같다). `./install.sh`로 깔았으면 보통 `~/.claude/skills/herdr-orchestrate`, Claude Code 플러그인으로 깔았으면 `~/.claude/plugins/cache/<마켓>/herdr-orchestrate-kit/<버전>/skills/herdr-orchestrate`다. 플러그인 폴더는 버전마다 바뀌므로 경로를 외워 두지 말고 이 줄의 경로를 쓴다.

## 0. 공용 실행기 — 프로젝트에 orch.sh를 복사하지 않는다

- 모든 로직은 이 스킬의 `bin/orch.sh` 하나에 있다(bash, 맥·리눅스 겸용). 프로젝트에는 다음 두 개만 둔다.
  - `.orch/config.sh`: 세션명, 경로, TEST_CMD, REVIEW_FOCUS
  - `.orch/bin/orch.sh`: 공용 실행기를 부르는 shim
- 그래서 스킬만 고치면 모든 프로젝트가 다음 호출부터 같은 버전을 쓴다. 프로젝트마다 복사본을 두면 판이 여러 개로 갈린다.
- 전역 설정은 `$S/config.sh`(모델 ID, 배분표 덮어쓰기, Mythos, 계정 풀, 코드모드, 메모리 하한)다. 재설치·플러그인 업데이트에도 남길 값은 `~/.config/herdr-orchestrate/config.sh`에 적는다(`$S` 안의 파일은 그때 통째로 바뀐다). 프로젝트 `.orch/config.sh`에 같은 이름을 적으면 그 프로젝트만 바뀐다.
- **출력 언어** `ORCH_LANG=ko|en|auto`(기본 auto = 로캘이 ko면 한국어, 아니면 영어). 설치할 때 고르고, `/herdr-config lang en` 또는 `orch.sh config lang en`으로 바꾼다. 사용자가 영어로 대화하면 en을 권한다. 현황판·설치 안내·실행기 출력·자동 단계 이름이 이 값을 따른다.
- **메모리**: `orch.sh`는 이 기기 사용 가능 메모리가 `ORCH_MIN_FREE_GB`(기본 3GB)보다 적으면 일꾼·리뷰어를 띄우지 않고 종료코드 4로 끝난다. 그러면 끝난 일꾼 탭부터 닫고, 그래도 모자라면 사용자에게 알린다.
- 새 프로젝트: `bash $S/bin/orch.sh init <루트> <세션명>`. 그 뒤 config.sh의 TEST_CMD·REVIEW_FOCUS와 WORKER.md를 채운다.
- 옛 프로젝트(`.orch/bin/orch.sh`가 shim이 아닌 사본): 같은 `init`을 돌린다. 옛 파일은 `.bak-날짜`로 보관된다. 옛 파일의 테스트 명령·리뷰 초점은 config.sh로 옮긴다. 그 프로젝트를 다른 세션이 지휘 중이면 먼저 그 세션이 쉬는지 확인한다.
- shim이 "실행기를 못 찾았다"고 하면(`./install.sh` 설치를 지우고 플러그인으로 옮겼거나, 플러그인을 지웠거나, 옛 shim) 같은 `bash $S/bin/orch.sh init <루트> <세션명>`을 다시 돌린다. config.sh·WORKER.md는 그대로 두고 shim만 바뀐다. 플러그인 업데이트로 버전 폴더가 바뀌는 것은 shim이 알아서 따라간다.
- **설치 방식**: `./install.sh`(스킬을 `~/.claude/skills`에 복사, herdr 설치, 리뷰·verify-law 질문) 또는 Claude Code 플러그인 `herdr-orchestrate-kit`(스킬 이름 `herdr-orchestrate-kit:herdr-orchestrate`·`herdr-orchestrate-kit:verify-law`, 명령 `/herdr-orchestrate-kit:herdr-config`). 플러그인은 herdr를 깔지 않고 리뷰·verify-law도 묻지 않는다. 그래서 처음 지휘할 때 `init` 뒤 `.orch/bin/orch.sh doctor`로 herdr가 있는지 보고, 없으면 사용자에게 설치를 부탁한다(`brew install herdr` 또는 `curl -fsSL https://herdr.dev/install.sh | sh`, 윈도우는 PowerShell에서 `irm https://herdr.dev/install.ps1 | iex`). 일꾼용 `claude --dangerously-skip-permissions` 경고 동의도 사용자가 터미널에서 한 번 해 둬야 한다. 두 방식을 같이 깔면 스킬이 두 번 잡히므로 하나만 쓰라고 알린다.
- `orch.sh doctor`로 버전·모델·계정 풀·shim·herdr 세션을 점검한다. 실행기를 고칠 때는 `ORCH_VERSION`을 올린다.

## 0. 과제 현황판 — 프로젝트를 시작할 때 먼저 묻는다
- **지휘를 시작하면 첫 과제를 띄우기 전에 `orch.sh board`를 본다.**
  - "아직 안 정함"이면 사용자에게 "과제 현황판도 같이 만들까? (폰에서 볼 수 있는 진행 현황 웹 페이지, 단계가 바뀔 때 자동 갱신)"라고 한 줄로 묻는다.
  - 좋다고 하면 `orch.sh board init`, 싫다고 하면 `orch.sh board off`를 부른다. off는 `BOARD=off`를 프로젝트 설정에 적어 다시 묻지 않는다.
  - "켬", "끔", "전용 판이 따로 있다"면 묻지 않고 그대로 간다.
- `board init`이 하는 일:
  - 현황판을 `.orch/board/index.html`로 만든다.
  - 웹 서버 폴더가 설정돼 있으면 거기에 링크를 걸고(`BOARD_LINK_DIR`, `BOARD_URL`, 아래 참고), 주기 갱신을 건다(맥은 launchd, 리눅스는 crontab, 기본 2분).
  - 마지막에 보는 주소를 출력한다. 그 주소를 사용자에게 준다.
- 판에 보이는 것: 완료·진행·대기 수, 진척 막대, 칸반(대기 → 개발·수정 → 테스트·검토 → 합침), 진행 중 과제의 단계·배분·모델·계정, 최근 합친 과제, `.orch/BACKLOG.md` 대기열, 계정 풀이 켜져 있으면 계정 사용량. 단계는 색만이 아니라 모양(● ◆ ■ ○ ✓)과 글로 구분한다.
- 진행 중 과제마다 상태가 붙는다(herdr 탭 상태 + 인계 커밋으로 판이 스스로 정한다):
  - ▶ 일하는 중: 일꾼 탭이 `working`.
  - ✓ 끝남: 일꾼이 쉬고, 단계를 적은 뒤에 인계·결과 파일이 커밋됨 → **지휘자가 받아 갈 차례**. 판에 ✓가 보이면 인계를 읽고 다음 단계(리뷰·테스터·병합)로 넘긴다.
  - ⏸ 기다림: 단계가 `대기 — <까닭>`, BACKLOG에 '…뒤', 또는 같은 과제의 verify-law 역할(T3X 등)이 일하는 중.
  - ⚠ 멈춤 의심: 일꾼이 쉬는데 인계가 없음 · 허락 창 · 화면 15분째 그대로 · 탭도 인계도 없음 → 그 탭을 읽어(`pane read`) 까닭을 확인한다.
- **단계는 저절로 적힌다(판이 켜진 프로젝트만).** `worker`는 "개발 중", `review-claude`·`review`는 "검증자 검토", `merge`는 합침으로 적는다.
- 그 밖의 단계는 바뀔 때마다 지휘자가 적는다: `orch.sh stage T "<단계>" ["누가"]`. 단계 글은 다음 중 하나로 시작해야 한다.
  - `개발 중`
  - `수정 중`(FIX 라운드)
  - `테스터 확인`(verify-law)
  - `검증자 검토`
  - `대기 — <까닭>`(예: "대기 — T3 병합 뒤"). 까닭을 꼭 적는다. 판이 그 글과 과제 번호로 무엇을 기다리는지 보여 준다.
  - `합침`
  - 영어도 된다: `developing` · `fixing` · `tester check` · `verifier review` · `waiting — <reason>`(`waiting: <reason>`) · `merged`. 현황판은 두 언어를 다 읽고, 자동으로 적는 단계는 `ORCH_LANG`을 따른다.
- 판은 단계가 바뀔 때마다 다시 만들어진다. 사용자에게 진행을 보고할 때 판 주소를 같이 준다.
- 다른 사람에게 진행을 보여 주려고 하면 전체 판 주소 대신 `orch.sh board share on`(전체 판을 웹에서 빼려면 `only`)으로 공유용 판을 만들어 그 주소를 준다. 과제 번호·단계·상태·만든 때만 들어 있다. 전체 판에는 제목·대기열·계정 사용량이 있다.
- 웹으로 보려면 사용자 설정(`~/.config/herdr-orchestrate/config.sh`)에 두 값을 적는다.
  - `BOARD_LINK_DIR=<웹 서버가 내보내는 폴더>`
  - `BOARD_URL=<그 서버 주소>`
  - 그러면 판 주소가 `<BOARD_URL>/<세션명>/`이 된다. 없으면 파일 경로(`file://…`)만 준다.

## 0. 리뷰·검증 켜고 끄기
- 리뷰어와 verify-law는 `./install.sh`로 깔 때 사용자가 고른다. 플러그인으로 깔았으면 묻지 않고 기본값(리뷰 모든 과제, verify-law 코딩 난이도 3 이상)으로 시작하므로, 사용자 설정 파일(`~/.config/herdr-orchestrate/config.sh`)이 아직 없으면 처음 지휘할 때 `orch.sh config`의 두 줄을 보여 주고 `/herdr-config`로 바꿀 수 있다고 한 번 알린다. 그 뒤에는 `/herdr-config` 명령(플러그인이면 `/herdr-orchestrate-kit:herdr-config`)이나 `orch.sh config`로 바꾼다. 설정 파일을 직접 고치지 않는다.
  - 리뷰어: 켬(모든 과제) | 난이도 N 이상만 | 끔
  - verify-law: **코딩 과제(`code`, `sec`)에만** 건다. 켬(코딩 난이도 N 이상, 기본 3) | 끔. 문서·PPT·조사 과제는 `+code`가 붙어도 verify-law를 걸지 않는다.
- **과제마다 리뷰·검증 전에 `orch.sh policy T`를 보고 따른다.** `review=off`면 리뷰를 건너뛰고(`review-claude`도 리뷰어 없이 `VERDICT: SKIPPED`를 낸다) 인계·테스트를 지휘자가 확인한 뒤 병합한다. `verify_law=off`면 verify-law를 부르지 않는다.
- 사용자가 대화로 "리뷰 꺼", "리뷰 없이 가", "검증은 4만", "이 프로젝트만 리뷰 켜"라고 하면 `orch.sh config review off`, `orch.sh config verify 4`, `orch.sh config review on --project`처럼 바로 바꾸고 결과 두 줄을 보여 준다. `--project`가 없으면 모든 프로젝트(사용자 설정), 있으면 그 프로젝트만이다. 프로젝트 값이 우선한다.
- 꺼진 상태에서 특정 과제만 리뷰하려면 `ORCH_REVIEW_FORCE=1 orch.sh review-claude …`.
- 보고에 리뷰·검증을 건너뛴 과제를 적는다.

## 0. 검증이 필요한 과제는 verify-law 스킬
`orch.sh policy T`가 `verify_law=on`인 코딩 과제(기본: 코딩 난이도 3·4), 그리고 그중 사용자가 직접 확인하던 것, 숫자·규칙이 조용히 틀릴 수 있는 과제는 **verify-law 스킬을 Skill 도구로 불러**(플러그인으로 깔았으면 이름이 `herdr-orchestrate-kit:verify-law`) 검증자·비판자·테스터를 개발자와 따로 띄운다(역할마다 새 탭, 파일로만 주고받음, 지휘자는 전달만). 그런 과제의 판정은 아래 3절의 리뷰어 하나로 끝내지 않는다. 쉬운 과제는 기본 법 테스터만.

## 1. 모델 배분 — 카테고리 × 난이도

지휘자가 과제마다 카테고리와 난이도를 정해 **지시서 첫머리에 `배분: code:4` 줄**(영어 `Allocation: code:4`도 된다)로 적는다. 그다음 `orch.sh worker auto …`로 띄우면 실행기가 그 줄을 읽어 모델·effort를 고른다. 직접 `worker code:4 …`로 줘도 된다.

난이도
1. 단순: 틀대로 하는 일. 틀리면 바로 보인다.
2. 보통: 할 일은 분명한데 손이 많이 간다.
3. 까다로움: 판단이 조금 필요하고, 틀리면 다시 해야 한다.
4. 어려움: 설계나 판단이 핵심이고, 틀려도 조용히 결과가 망가진다.

| 카테고리 | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| `code` 코딩 | Opus medium (25) | Opus high (33) | Opus xhigh (60) | Opus xhigh (60) |
| `doc` 문서·사업계획·보고서 | Sonnet high (16) | Opus medium (25) | Sonnet xhigh (33) | Opus xhigh (60) |
| `ppt` PPT·엑셀·발표자료 | Sonnet medium (9) | Sonnet high (16) | Sonnet xhigh (33) | Opus xhigh (60) |
| `research` 조사·요약·정리 | Sonnet high (16) | Opus medium (25) | Opus high (33) | Opus xhigh (60) |
| `review` 리뷰 | Opus xhigh (항상) | | | |
| `sec` 보안·방어 전용 | Opus medium | Opus high | Opus xhigh | **Mythos high** |
| `review-sec` 보안 과제 리뷰 | Mythos high | | | |

괄호는 상대 비용이다(5.5 세대 측정값, Sonnet 5.5 Max=100 기준). 기본 모델 ID는 Opus `claude-opus-5-6`, Sonnet `claude-sonnet-5-6`, Mythos `claude-mythos-5-2`다. Fable(`claude-fable-5-2`)은 기본 배분표에 없고, 칸을 바꿔 쓸 때만 뜬다.
- **모델에 접근할 수 없으면 config.sh에서 바꾼다.** 예: Opus 5.6이 없으면 `MODEL_OPUS=claude-opus-5-5`, 코딩 4를 Fable로 쓰려면 `ALLOC_code_4="fable high"`. `orch.sh which code:4`로 결과를 확인한다.
- **Mythos는 보안·방어 과제 전용이다.**
  - Mythos는 Fable과 같은 계열에서 이중 용도 안전장치를 뺀 판으로, 승인된 조직·계정에만 열린다. 일반 코딩·문서 품질은 Fable과 같다.
  - 기본값(`ORCH_MYTHOS=0`)에서는 `sec:4`·`review-sec`도 Opus xhigh로 뜬다. 승인된 계정이 있을 때만 `ORCH_MYTHOS=1`로 켠다. 계정 풀을 쓰면 `ORCH_MYTHOS_EMAILS`(로그인 메일) 또는 `ORCH_MYTHOS_ACCOUNTS`(폴더 이름)로 허용 계정을 정한다.
  - 취약점 분석, 보안 코드 리뷰, 방어 도구처럼 승인 목적에 맞는 과제에만 지시서에 `배분: sec:4`로 명시해 쓴다. 보안 과제 리뷰는 `review-claude T <pane> <wt> review-sec`이다.
  - 일반 과제(code·doc·ppt·research·review)에는 쓰지 않는다. 다른 모델의 한도를 피하려고 쓰지도 않는다.
  - 허용 계정이 모두 막히면 Opus xhigh로 대체되고(보안 요청 일부를 거절할 수 있음) "(Mythos 대체)"로 기록된다.
- **Max effort는 쓰지 않는다.** 점수에 비해 비용이 크다.
- 코딩 4와 리뷰도 Opus xhigh다. 아래의 Fable 한도·대체 설명은 `ALLOC_…="fable …"`로 Fable을 켠 칸에만 해당한다.
- 지휘자 세션은 사용자가 띄우는 세션이라 모델·effort를 바꾸지 않는다. 고른다면 Opus xhigh가 Max와 점수가 비슷하고 비용은 절반이다.
- 옛 tier 이름도 그대로 받는다: `fable`=code:4, `opus-high`=code:2, `opus`=code:1, `sonnet`=research:1, `opusmax`=code:4(Opus xhigh). 새로 쓰지는 않는다.
- `orch.sh which <배분>`은 무엇으로 풀리는지만 보여 준다. 실제로 띄운 모델은 `.orch/models.log`에 쌓이고 `orch.sh models [T]`로 본다. **사용자 보고에 과제별 배분과 실제 모델을 적는다.** Fable 대체로 넘어간 과제도 표시한다.

**코드모드: 코드를 고치는 일꾼은 코드모드로 띄운다(`ORCH_CODE_MODE=1`, 기본).**
- `code`·`review`는 실행기가 항상 켠다.
- 다른 카테고리도 코드를 고치면 `+code`를 붙인다(예: `doc:3+code`, 엑셀을 스크립트로 만드는 `ppt:2+code`).
- Fable 대체로 다시 띄우는 일꾼과 리뷰 FIX를 고치는 일꾼도 같은 실행 함수(`launch`)를 거치므로 자동으로 코드모드다.
- 켜는 방식: 일꾼 탭 셸에서만 `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE=1`. `~/.claude/settings.json` env에는 넣지 않는다. 넣으면 원격 제어·Claude in Chrome 같은 기능이 꺼져 지휘 세션까지 영향을 받는다.
- 첫 실행 때 뜨는 "Code Mode (experimental)" 확인창은 실행기가 Down·Enter로 "Yes"를 고른다. 화면에 `Code Mode (experimental) is on`이 보이면 된 것이다. `isn't available`이 뜨면 실행기가 경고한다. 그런 환경이면 `ORCH_CODE_MODE=0`으로 끈다.

**계정 풀(선택 기능) — 정당하게 가진 여러 계정(개인·회사 등) 중 여유 있는 계정을 고른다. 계정마다 약관을 지키고, 회사 프로젝트는 `ORCH_ACCOUNT`로 회사 계정에 묶는다.**
- 기본값 `ORCH_POOL=auto`: `~/.claude-accounts/`(`ORCH_ACCOUNTS_DIR`) 아래에 로그인된 계정 폴더가 있을 때만 켜진다. 계정이 하나면 풀 없이 지휘 세션 계정(기본 `~/.claude`)으로 돈다. 강제로 켜려면 `1`, 끄려면 `0`.
- 계정 추가: `mkdir -p ~/.claude-accounts/<이름> && CLAUDE_CONFIG_DIR=~/.claude-accounts/<이름> claude` → `/login`. `ORCH_POOL_EXCLUDE="계정 …"`로 뺄 수 있다.
- 일꾼·리뷰어를 띄울 때마다 실행기(`bin/pool.py`)가 계정별 사용량(5시간·주간 전체·주간 Fable 사용률과 리셋 시각)을 읽는다. 10분 캐시이고 모델 토큰은 쓰지 않는다.
  - 상한: 5시간 90%, 주간 95%, Fable 95% 이상인 계정에는 새 일꾼을 보내지 않는다.
  - **상한 안의 계정 중 주간 리셋이 가장 빠른 계정부터 쓴다.** Fable 과제는 Fable 리셋, 그 밖은 주간 전체 리셋 기준이다. 리셋이 먼 계정을 먼저 쓰면 리셋이 가까운 계정의 남은 몫이 리셋으로 버려진다. 리셋이 늦은 몫은 나중에 써도 사라지지 않는다.
  - **Fable 몫 지키기(선택, 기본 꺼짐).** Fable을 쓰도록 바꿨다면 `ORCH_FABLE_RESERVE=70`처럼 켠다. Fable도 주간 전체 한도를 같이 쓴다. 그래서 Opus·Sonnet 과제가 Fable이 남은 계정을 먼저 쓰면 Fable 과제가 Opus로 밀린다. Fable이 아닌 과제는 다음 순서로 보낸다.
    1. Fable이 바닥난 계정(어차피 Fable은 못 씀)
    2. Fable이 남은 계정의 주간 전체가 `ORCH_FABLE_RESERVE`% 미만
    3. 그 나머지(다른 데가 다 막혔을 때만)
  - 그 계정에 이미 도는 herdr 일꾼이 있으면 일꾼 하나당 3시간 늦은 것으로 친다(5시간 한도에 몰리지 않게). 사용자 대화 세션은 세지 않는다. 지휘 세션 계정은 2시간 앞당겨 친다.
  - 지휘 세션 계정 보호(선택): `ORCH_CONDUCTOR_ACCOUNT=<계정>`이면 그 계정에는 5시간 60%(`ORCH_CONDUCTOR_MAX`) 미만이고 도는 일꾼이 1개(`ORCH_CONDUCTOR_WORKERS`) 미만일 때만 일꾼을 둔다. 일꾼이 지휘 세션의 한도를 다 써 버리면 지휘자와 대화를 못 하기 때문이다.
- 계정은 일꾼 탭마다 `CLAUDE_CONFIG_DIR`로 지정한다. herdr 서버를 어느 계정으로 띄웠는지는 상관없다.
- `orch.sh usage [refresh]`로 계정 상태를 본다. 과제별 계정은 `orch.sh models`에 남는다. **사용자 보고에 과제별 모델과 계정을 적는다.**
- 지휘 세션 자신의 5시간 사용량도 지휘를 시작·재개할 때와 일꾼을 띄우기 전에 `orch.sh usage`로 본다. 90%를 넘으면 사용자에게 알리고, 사용자가 다른 계정으로 세션을 다시 띄우게 한다.
- `ORCH_ACCOUNT=<계정>`(프로젝트 config.sh)이면 그 프로젝트의 일꾼·리뷰어·Mythos를 그 계정에서만 띄운다. 한도에 걸리면 다른 계정으로 옮기지 않고 리셋을 기다린다.
- 계정 로그인이 만료되면 `usage`에 "login expired"가 나오고 풀에서 빠진다. `CLAUDE_CONFIG_DIR=~/.claude-accounts/<계정> claude auth login`으로 다시 로그인한다.
  - 맥에서 SSH로 로그인하면 키체인에 쓰지 못해 새 토큰이 그 계정 폴더의 `.credentials.json`에만 저장될 수 있다. 그때는 로컬 터미널에서 다시 로그인하거나, 그 파일 내용을 키체인 항목 `Claude Code-credentials-<설정 경로 sha256 앞 8자리>`로 옮기고 파일은 지운다.
  - 계정마다 키체인 항목이 따로라서, 다시 로그인해도 다른 계정 세션은 끊기지 않는다.

**한도에 걸리면 다른 계정으로 옮긴다. Fable 여유가 있는 계정이 하나도 없을 때만 Opus xhigh로 대체한다.** (풀이 꺼져 있으면 Fable 한도는 바로 Opus xhigh로, 5시간·주간 전체 한도는 리셋을 기다린다.)
- 한도 화면 문구는 자주 바뀐다. 지금까지 본 문구는 다음과 같다.
  - "You've reached your Fable limit … Switch models?"
  - "Fable limit reached · continuing on …"(크레딧으로 계속 돎)
  - "You've hit your Fable limit · resets <날짜> at <시각>" + 1. Stop and wait / 2. Wait here / 3. Switch to usage credits
  - "Usage limit reached · set to continue automatically at <시각>"
- 실행기가 한도로 보는 경우는 두 가지다.
  - Fable 한도: Fable 이름이 든 막힘 문구("hit your Fable limit", "reached your Fable limit", "Fable limit reached")
  - 5시간·주간 전체 한도: "hit/reached your … limit"과 한도 창 선택지가 함께 있을 때
  - 문구가 또 바뀌면 `is_limited`만 고친다.
  - **사용량 경고 띠는 한도가 아니다.** "… of your weekly Fable limit · resets <날짜>"처럼 resets가 들어간 경고 띠를 막힘으로 오판하면 여유 있는 계정이 며칠씩 풀에서 빠진다. 그래서 막힘 화면에만 나오는 말만 본다. 의심되면 그 계정으로 `claude -p --model <Fable 모델 ID> "hi"`를 돌려 직접 확인한다.
  - 계정 풀은 사용량 조회 시각(`api_ts`)을 기준으로 10분마다 다시 읽는다. 한도를 기록하면 다음 배치 때 바로 다시 확인한다.
- **크레딧으로 계속 돌리지 않는다.** 한도 확인창이 떠 있는 동안에는 Enter·숫자를 보내지 않는다(기본값 1번은 멈춤, 3번은 사용 크레딧).
- 한도 화면이 보이면 대체한다. 보는 곳은 다음과 같다.
  - `worker`: 띄운 뒤 25초
  - `watch`: 인계를 기다리는 동안 30초마다
  - `handoff T <pane>`: 확인할 때
  - `review-claude`: 리뷰하는 동안
  - `sweep`: 세션의 모든 탭을 훑는다. **일꾼 상태를 확인할 때마다 돌린다.**
- 대체(fallback) 순서
  1. 걸린 계정을 화면의 "resets …" 시각까지 풀에서 뺀다(못 읽으면 12시간). 기록은 기기 공용 `~/.claude/orch-state/limit.<계정>.<fable|all>`이다.
  2. claude를 끈다. 확인창은 Esc로 닫고, 창이 없을 때만 /exit를 보낸다. 그래도 살아 있으면 Ctrl+C를 두 번 보낸다. `process-info`로 꺼졌는지 확인한다.
  3. 같은 탭·worktree에 같은 배분으로 다시 띄운다. 이때 계정은 풀에서 새로 고른다. Fable 여유가 있는 계정이 없으면 Opus xhigh로 뜬다. 새 일꾼은 git 상태부터 확인하고 이어서 마친다.
- 실행기는 claude가 아직 떠 있는 탭에는 새 claude를 띄우지 않는다. 명령이 그 claude의 입력창으로 들어가기 때문이다.

## 2. 과제 나누기와 지시서

- **파일 소유 영역이 겹치지 않게** 나눈다. 같은 파일을 두 과제가 만들면 add/add 충돌이 난다.
- **설계 문서(DESIGN.md 등)와 데이터 계약 파일은 지휘자가 고치고, 지시서보다 먼저 커밋한다.** 일꾼은 고치지 않고 인계 메모에 요청으로 적는다.
- 규칙(로직)과 화면(view)처럼 짝이 되는 일은 쌍 과제로 나눠 병렬로 돌린다. 화면 쪽은 로직 쪽의 "인터페이스" 커밋을 merge해서 쓴다. 같은 파일을 고쳐야 하는 과제는 차례로 돌린다.
- 같은 입력을 읽기만 하는 과제끼리는 병렬로 돌려도 된다. 앞 과제의 산출물이 필요하면 앞 과제를 병합한 뒤 시작한다.

지시서(`.orch/tasks/<T>.md`)에 넣을 것
- `배분: <카테고리>:<난이도>[+code]` 줄
- 사용자 원문 인용("사용자(날짜): …")과 지휘자가 해석한 뜻
- 먼저 읽을 파일, 입력, 지금 문제(지휘자 관찰)
- Interfaces(함수명·시그니처·컬럼·키·출력 경로)
- **소유**(고쳐도 되는 파일)와 금지 경로. 예: "T41이 동시에 고치는 중 — 손대지 말 것"
- 측정 목표 숫자, 확인 방법(테스트, 스모크 명령), 스크린샷 경로 `.orch/shots/<T>/`
- 인계에 넣을 것(측정 표, 설계 문서 문구 제안), "끝나면 인계 메모, 커밋, DONE T"

도는 중인 일꾼에게 새 요구가 생기면 지시서 끝에 `[지휘자 추가 지시]`로 사용자 원문과 함께 덧붙이고 그 일꾼에게 알린다. 아이디어가 연달아 오면 "지금 작업 중 / 다음 / 그다음" 대기열 순서와 그 이유(파일 충돌 등)를 한 번에 답한다.

## 3. 띄우고 기다리고 병합하기

일꾼은 전부 `--dangerously-skip-permissions`로 띄운다(무인 실행이라 권한 확인창에 답할 사람이 없다. 처음 한 번은 사용자가 `claude --dangerously-skip-permissions`를 직접 실행해 경고에 동의해 둬야 한다). **일꾼마다 새 탭**으로 띄운다(`tab create`). 칸 나누기(pane split)는 폰·작은 화면에서 못 봐서 쓰지 않는다.

```bash
O=.orch/bin/orch.sh
wt=$($O wt T)                 # $WTROOT/T, 브랜치 task/T, 폴더 신뢰 자동 등록
p=$($O pane "$wt" T)          # 새 탭
$O worker auto w-t "$p" T     # 지시서의 배분대로. 프롬프트만 보내고 반환
$O watch T "$p" w-t           # 인계 커밋까지 대기 + 한도 자동 대체 (Monitor/백그라운드로)
$O sweep                      # 상태를 볼 때마다: 모든 탭의 한도 화면을 찾아 대체
```

- **일꾼을 띄운 같은 턴에 대기(`watch`)를 백그라운드로 건다.** 대기를 안 걸어 두면 일꾼이 끝난 지 한참 지나도 지휘자가 모른다. 에이전트 상태(idle/working)는 오락가락하므로 인계 커밋을 기준으로 한다. 기다리는 동안 다음 지시서를 쓴다.
- 끝나면
  1. 인계 메모를 읽는다. 화면 과제는 스크린샷을 직접 본다.
  2. 코드·지표 과제는 `$O review-claude T <빈 탭 pane> "$wt"`(Opus xhigh, 코드모드)로 리뷰한다. 판단·문서처럼 사용자가 확정할 결과물은 지휘자가 직접 훑는다. FIX면 같은 worktree에 일꾼을 다시 띄워 고친다(코드 맥락이 있는 같은 일꾼이 있으면 그 일꾼에 보낸다). 리뷰는 2라운드까지만 한다. 그 뒤의 사소한 지적은 지휘자가 확인하고 병합한다.
  3. 다 쓴 탭은 `herdr --session <s> pane close <pane>`로 닫는다. **병합 전에 닫는다** — 탭 셸이 worktree 폴더를 열고 있으면 윈도우에서는 폴더가 지워지지 않는다.
  4. `$O merge T`로 병합한다(--no-ff, worktree·브랜치 정리). 여러 과제는 의존 순서대로 병합한다.
  5. 병합 뒤 main에서 테스트 전체를 돌린다. 산출물을 다시 만들어 숫자가 문서와 맞는지 대조한다(병합 뒤에 숫자가 달라지는 일이 실제로 있다).
- 버전 단위로 묶는다. 기능 → 리뷰 → 병합 → 마무리 과제(개발일지, 영상·캡처) → 태그 → 배포 링크와 함께 보고한다.

## 4. 새 프로젝트에 세팅하기

1. `bash $S/bin/orch.sh init <루트> <이름>`을 돌리고 `.orch/config.sh`(TEST_CMD, REVIEW_FOCUS)와 `.orch/WORKER.md`(템플릿의 `<…>` 칸)를 채운다. `.orch`를 커밋한다.
   - 이때 사용자에게 과제 현황판을 같이 만들지 묻는다(0절 "과제 현황판").
2. 전용 named session을 띄운다: `.orch/bin/orch.sh server`. 이미 떠 있으면 그대로 둔다. 다른 프로젝트 세션은 건드리지 않는다.
3. 설계 문서·계약 파일을 커밋하고 지시서를 쓴다.
4. 사용자에게 접속 명령을 준다: `herdr session attach <이름>`. 사용자가 다른 기기에서 보면 `ssh -t <사용자>@<호스트> "<herdr 경로> session attach <이름>"`으로 준다.

## 5. 막히는 지점

- **폴더 신뢰 확인창은 자동 수락한다.** `orch.sh wt`가 `templates/trust_dir.py`로 `$WTROOT`와 새 worktree를 이 기기의 모든 Claude 설정에 신뢰 등록한다. 그래도 확인창이 뜨면 실행기가 Down·Enter로 넘긴다. 30초 안에 준비 화면이 안 뜨면 과제를 보내지 않고 실패로 끝난다. 이때 Enter를 보내면 남은 확인창에서 No가 눌려 claude가 꺼진다.
- `herdr agent start`로 띄우면 코드모드 확인창이 기본값 No로 넘어가고 첫 프롬프트도 사라질 수 있다. 그래서 실행기는 모든 Claude 일꾼·리뷰어를 `pane run`으로 띄운다. 띄우기 전에 `clear`로 앞 일꾼의 화면 글자를 지운다. 남은 글자가 준비 판정이나 한도 판정을 속이기 때문이다.
- **일꾼 계정은 계정 풀이 고른다(1절).** 풀이 꺼져 있으면 orch.sh를 부른 지휘 세션의 계정을 따라간다. 실제 계정은 `ps eww <claude pid>`의 CLAUDE_CONFIG_DIR로 확인한다.
- 일꾼 확인창에 지휘자가 send-keys로 답하거나 일꾼을 강제 종료하면, auto 모드 분류기가 감독 회피로 보고 막을 수 있다. 실행기가 넘기는 확인창 세 가지(폴더 신뢰, 코드모드, 한도) 말고는 우회하지 말고 사용자에게 부탁한다.
- 일꾼이 띄운 백그라운드 셸이나 Monitor가 남아 있으면 일꾼이 종료되지 않는다. WORKER.md 끝내기 규칙에 정리를 넣는다. `orch.sh exit`가 막히면 `pane close`로 닫거나 사용자에게 부탁한다.
- Codex 리뷰어(`orch.sh review`)는 Codex 크레딧이 있을 때만 쓴다(모델은 `CODEX_MODEL`). Codex가 리뷰 파일을 커밋하지 못하면 지휘자가 커밋한다.
- 인계 15줄 규칙은 자주 무너진다(100줄 넘는 인계도 나온다). 측정 표는 따로 붙이게 하고, 본문이 15줄을 넘으면 리뷰에서 FIX로 본다.
- **윈도우**: 지휘 세션의 Bash 도구(Git Bash)에서 그대로 쓴다. 실행기가 알아서 처리하는 것:
  - herdr 탭 셸이 PowerShell이면 PowerShell 문법으로 일꾼을 띄운다(cmd.exe 탭은 지원하지 않는다).
  - 윈도우의 herdr `process-info`는 탭 셸만 보여 주므로, claude가 떠 있는지는 셸의 자식 프로세스로 확인한다.
  - `python3`가 없으면 `python`·`py`를 쓴다.
  - herdr 서버는 `orch.sh server`가 WMI로 띄워서 셸이 끝나도 살아 있다. `herdr --session … server`를 Bash 도구로 직접 띄우면 셸이 끝날 때 같이 꺼질 수 있다.
- zsh가 없는 서버도 있다. 실행기가 bash로 짜인 이유다. herdr가 `~/.local/bin`에만 있는 기기는 PATH에 넣거나 config.sh에 `HERDR=` 경로를 적는다.

## 6. 사용자 보고

- 단계(Phase·버전)가 끝날 때마다 보고하고 다음 단계로 간다. 사용자가 고를 일은 (a)/(b) 선택지와 내 추천 하나로 묻는다. "나한테 묻지 마"라고 한 종류는 정해서 진행한다.
- 보고 형식: 결론 한 줄 → 바뀐 것 → 검증(테스트 수, 측정 표, 숫자) → 남은 문제 → 지금 도는 것 → 다음. 사실과 해석을 나눈다. 가설이 틀렸으면 그대로 말한다. 인계 메모를 그대로 붙이지 않는다.
- 과제별 배분과 실제 모델·계정(`orch.sh models`)을 적는다. Fable 대체로 넘어간 과제도 적는다.
- 현황판이 켜져 있으면 판 주소를 붙인다.
