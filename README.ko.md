# herdr-orchestrate-kit

[English](README.md) | **한국어**

Claude Code 세션 하나가 **지휘자**가 되어, [Herdr](https://herdr.dev) 터미널 탭 여러 개에 **Claude 일꾼**을 병렬로 띄워 프로젝트를 나눠 구현하게 하는 스킬 묶음이다.

- **herdr-orchestrate**: 지휘자 운영법(SKILL.md)과 공용 실행기 `orch.sh`. 과제마다 `카테고리:난이도`(예: `code:4`)를 적으면 모델·effort를 골라 일꾼을 띄우고, git worktree로 과제를 나누고, 인계 → 리뷰 → 병합까지 진행한다. 사용 한도에 걸린 일꾼은 자동으로 다른 계정·모델로 이어서 띄운다.
- **verify-law**: 검증이 중요한 과제(코딩 난이도 3·4 등)에서 검증자·비판자·테스터를 개발자와 따로 띄워 파일로만 주고받게 하는 리뷰 절차. 통과한 검증안은 "법(laws/)"으로 쌓여 다음 과제에 다시 쓴다. herdr-orchestrate가 필요할 때 부른다.
- **과제 현황판(선택)**: 프로젝트를 시작할 때 물어보고, 좋다고 하면 진행 현황을 폰에서도 보이는 웹 페이지 한 장으로 만든다. 일꾼·리뷰·병합 때마다 저절로 갱신된다.

## 소개 영상

https://github.com/user-attachments/assets/bab0ec97-1352-444c-9137-93e239617f89

86초. 실제 herdr 일꾼 3개가 동시에 일하는 화면, 다른 PC에서 `herdr --remote`로 들여다보는 화면, 리뷰어와 verify-law(검증자·비판자·개발자·테스터) 구조, `/herdr-config`로 켜고 끄기, 병합까지. ([mp4 내려받기](docs/video/herdr-orchestrate-kit.mp4))

| 0:00 실제 일꾼 화면 | 0:56 verify-law 구조 |
|---|---|
| ![](docs/video/poster.jpg) | ![](docs/video/verify-law.jpg) |

영상 원본(HyperFrames 프로젝트)은 [`video/`](video/)에 있다.

## 구성도

### 전체 구조

```mermaid
flowchart TB
    U([사용자]) -->|"herdr로 해"| C

    subgraph CC["Claude Code"]
        C["지휘자 세션<br/>(herdr-orchestrate 스킬)"]
    end

    C -->|"계획·과제 분할<br/>지시서 .orch/tasks/T.md"| O

    subgraph SK["skills/herdr-orchestrate (스킬 폴더)"]
        O["bin/orch.sh<br/>공용 실행기"]
        CFG["config.sh<br/>모델 ID·배분표·선택 기능"]
        P["bin/pool.py<br/>계정 풀 (선택)"]
        CFG -.-> O
        O -.->|계정이 여러 개일 때만| P
    end

    UCFG["~/.config/herdr-orchestrate/config.sh<br/>사용자 덮어쓰기"] -.-> O
    PCFG["프로젝트 .orch/config.sh<br/>세션명·TEST_CMD"] -.-> O

    O -->|"pane run / send-text"| H

    subgraph H["herdr 세션 (프로젝트마다 하나)"]
        W1["탭: 일꾼 T1<br/>code:4 → Opus xhigh"]
        W2["탭: 일꾼 T2<br/>doc:2 → Opus medium"]
        R1["탭: 리뷰어<br/>review → Opus xhigh"]
    end

    subgraph G["git 저장소"]
        M[("main")]
        WT1[("worktree task/T1")]
        WT2[("worktree task/T2")]
    end

    W1 --> WT1
    W2 --> WT2
    R1 -.->|"diff 읽고 .orch/review/T.md"| WT1
    WT1 -->|"인계 커밋 → 리뷰 PASS → merge --no-ff"| M
    WT2 --> M

    P -.->|"5시간·주간·Fable 사용률"| ACC["~/.claude<br/>~/.claude-accounts/*"]
```

### 과제 하나의 흐름

```mermaid
sequenceDiagram
    participant C as 지휘자
    participant O as orch.sh
    participant W as 일꾼 (herdr 탭)
    participant R as 리뷰어 (herdr 탭)
    C->>C: 지시서 tasks/T.md 작성 (배분: code:4)
    C->>O: wt T → pane → worker auto
    O->>W: 모델·effort·계정 골라 claude 실행 + 과제 전달
    C->>O: watch T (백그라운드)
    loop 30초마다
        O->>W: 화면 확인 — 한도에 걸렸으면 끄고 다른 계정/모델로 이어서
    end
    W-->>O: 인계 메모 커밋 (.orch/handoff/T.md)
    C->>O: review-claude T
    O->>R: 리뷰 실행
    R-->>C: VERDICT: PASS / FIX
    alt FIX
        C->>O: 같은 worktree에 일꾼 다시 (최대 2라운드)
    else PASS
        C->>O: merge T → main에서 전체 테스트
    end
```

### verify-law (검증이 중요한 과제)

```mermaid
flowchart LR
    V["검증자<br/>plans/T.md"] --> K["비판자<br/>critic/T.md"]
    K -->|REVISE| V
    K -->|"PASS → laws/ 공포"| X
    D["개발자<br/>(검증안은 못 봄)"] -->|구현 인계| X["테스터<br/>results/T.md"]
    X --> V2["검증자<br/>결과 검토"]
    V2 -->|불합격 fail/T-rN.md| D
    V2 -->|합격| MG["병합"]
```

역할마다 따로 띄운 세션(새 탭)이 정해진 파일로만 주고받는다. 지휘자는 전달·순서만 맡고 판정을 대신하지 않는다.

## 요구사항

| 필요 | 비고 |
|---|---|
| [Claude Code](https://claude.com/claude-code) | 로그인된 계정 하나면 된다 |
| [herdr](https://herdr.dev) | 터미널 에이전트 멀티플렉서(Apache-2.0). 없으면 `install.sh`가 Homebrew로 설치한다 |
| git | worktree로 과제를 나눈다 |
| 파이썬 3 | 계정 풀·폴더 신뢰 등록 도우미. `python3`가 없으면 `python`·`py`를 쓴다 |
| bash | 맥 기본 bash 3.2, 리눅스 bash 5, 윈도우는 Git Bash(Git for Windows) |

맥·리눅스·윈도우에서 돈다.

**윈도우**
- 설치·실행은 **Git Bash**에서 한다(Claude Code도 윈도우에서 Git Bash를 쓴다). `./install.sh`도 Git Bash에서 돌린다.
- herdr 설치(PowerShell): `powershell -ExecutionPolicy Bypass -c "irm https://herdr.dev/install.ps1 | iex"`
- herdr 탭의 기본 셸은 PowerShell이다. 실행기가 탭 셸을 알아보고 PowerShell 문법으로 일꾼을 띄우므로 따로 설정할 것은 없다(cmd.exe 탭은 지원하지 않는다).
- herdr 서버는 `orch.sh server`로 띄운다. 이렇게 하면 Claude 셸이나 SSH가 끝나도 서버가 같이 꺼지지 않는다.
- 계정 풀은 윈도우에서 사용량 API로만 읽고, 계정별로 도는 일꾼 수는 세지 않는다.

## 설치

### Claude Code 플러그인으로(권장)

Claude Code에서:

```
/plugin marketplace add kjy7097/herdr-orchestrate-kit
/plugin install herdr-orchestrate-kit@herdr-orchestrate-kit
```

터미널에서는 `claude plugin install herdr-orchestrate-kit --marketplace kjy7097/herdr-orchestrate-kit` 한 줄로 같은 일을 한다(마켓플레이스도 같이 추가한다). Claude Code를 다시 열면(또는 `/reload-plugins`) 다음이 생긴다:
- 스킬 `herdr-orchestrate-kit:herdr-orchestrate`, `herdr-orchestrate-kit:verify-law` (평소처럼 "herdr로 해"라고 하면 된다)
- 명령 `/herdr-orchestrate-kit:herdr-config`. 아래에 나오는 `/herdr-config`와 같은 명령이다. 플러그인 명령은 앞에 플러그인 이름을 붙여야만 불리므로, 이 문서에서 `/herdr-config`라고 한 곳은 `/herdr-orchestrate-kit:herdr-config`로 친다

플러그인은 이것만 깐다. 나머지는 처음 한 번 직접 한다:
1. herdr가 없으면 설치한다: `brew install herdr` 또는 `curl -fsSL https://herdr.dev/install.sh | sh` (윈도우는 [요구사항](#요구사항) 참고). 지휘자가 `orch.sh doctor`로 확인하고 없으면 알려 준다.
2. 권한 경고에 한 번 동의해 둔다(아래 **처음 한 번**).
3. 리뷰·verify-law는 기본값(리뷰 모든 과제, verify-law 코딩 난이도 3 이상)으로 시작한다. 언제든 `/herdr-orchestrate-kit:herdr-config`로 바꾼다(아래 "리뷰·검증 켜고 끄기"). 설정은 `~/.config/herdr-orchestrate/config.sh`에 남아 플러그인을 업데이트해도 그대로다.

업데이트: 공식이 아닌 마켓플레이스는 `/plugin`의 **Marketplaces**에서 자동 업데이트를 켜지 않으면 저절로 바뀌지 않는다. 직접 하려면 `claude plugin marketplace update herdr-orchestrate-kit` 다음 `claude plugin update herdr-orchestrate-kit@herdr-orchestrate-kit`, 그리고 Claude Code를 다시 연다. 플러그인은 `~/.claude/plugins/cache/herdr-orchestrate-kit/herdr-orchestrate-kit/<버전>/`에 깔려서 버전마다 폴더가 바뀐다. 프로젝트의 shim(`.orch/bin/orch.sh`)이 부를 때마다 지금 버전을 찾으므로 업데이트한 뒤에도 프로젝트는 그대로 돈다.

**설치 방식은 하나만 쓴다.** `./install.sh`로 깐 사본이 `~/.claude/skills/`에도 있으면 Claude Code가 스킬을 둘 다 읽는다(`herdr-orchestrate`와 `herdr-orchestrate-kit:herdr-orchestrate`). 플러그인으로 옮길 때는 먼저 `./uninstall.sh`를 돌린다. 둘 다 깔려 있는 동안 프로젝트 shim은 `~/.claude/skills` 사본을 쓴다.

### 직접 설치(install.sh)

```bash
gh repo clone kjy7097/herdr-orchestrate-kit && cd herdr-orchestrate-kit && ./install.sh
```

`install.sh`가 하는 일(여러 번 돌려도 된다):
1. `herdr`가 없으면 `brew install herdr`. Homebrew가 없으면 공식 설치 방법을 안내한다:
   - `curl -fsSL https://herdr.dev/install.sh | sh` (`~/.local/bin/herdr`에 설치. `~/.local/bin`을 PATH에 넣는다)
   - `mise use -g herdr`, 또는 [릴리스 실행 파일](https://github.com/herdrdev/herdr/releases)
2. 스킬 두 개를 `~/.claude/skills/`에 복사한다. 이미 있고 내용이 다르면 `~/.claude/skill-backups/<스킬>.bak-<날짜>`로 옮겨 둔다(skills 폴더 안에 백업을 두면 같은 이름의 스킬이 두 번 읽히기 때문).
3. 슬래시 명령 `/herdr-config`를 `~/.claude/commands/`에 넣는다.
4. 실행 권한을 주고, 문법·`orch.sh version`으로 설치를 확인한다.
5. 재설치해도 남는 사용자 설정 파일 `~/.config/herdr-orchestrate/config.sh`를 (없을 때만) 만든다.
6. 리뷰어·verify-law를 쓸지 묻는다(아래 "리뷰·검증 켜고 끄기").

herdr를 직접 설치하려면 `./install.sh --no-herdr`.

**처음 한 번**: 일꾼은 무인으로 돌아야 해서 `--dangerously-skip-permissions`로 뜬다. 터미널에서 `claude --dangerously-skip-permissions`를 한 번 직접 실행해 경고에 동의해 둔다. 일꾼은 자기 git worktree 안에서만 일하도록 지시받지만, 권한 확인 없이 명령을 실행한다는 점을 알고 쓴다.

## 사용 예

Claude Code에서 프로젝트를 열고 계획을 세운 뒤:

```
> 이 계획 herdr로 해
```

지휘자가 하는 일(스킬이 안내한다):

```bash
S=~/.claude/skills/herdr-orchestrate   # 스킬 폴더: ./install.sh면 이 경로, 플러그인이면 스킬을 불러올 때
                                       # Claude Code가 보여 주는 "Base directory for this skill"
bash $S/bin/orch.sh init . myproj   # .orch/config.sh, .orch/bin/orch.sh(shim), WORKER.md

O=.orch/bin/orch.sh
$O server                   # 프로젝트 전용 herdr 세션 서버
wt=$($O wt T1)              # worktree + 브랜치 task/T1
p=$($O pane "$wt" T1)       # 새 탭
$O worker auto w-t1 "$p" T1 # 지시서의 "배분: code:4" 대로 띄움
$O watch T1 "$p" w-t1       # 인계 커밋까지 대기(한도 자동 대체)
$O review-claude T1 "$p2" "$wt"
$O merge T1
```

진행 상황은 다른 터미널에서 `herdr session attach myproj`로 본다. 배분이 어떤 모델로 풀리는지만 보려면 `orch.sh which code:4`.

## 모델 배분과 바꾸는 법

| 카테고리 | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| `code` | Opus medium | Opus high | Opus xhigh | Opus xhigh |
| `doc` | Sonnet high | Opus medium | Sonnet xhigh | Opus xhigh |
| `ppt` | Sonnet medium | Sonnet high | Sonnet xhigh | Opus xhigh |
| `research` | Sonnet high | Opus medium | Opus high | Opus xhigh |
| `review` | Opus xhigh | | | |
| `sec` (보안 전용) | Opus medium | Opus high | Opus xhigh | Mythos high |

기본 모델 ID: Opus `claude-opus-5-6`, Sonnet `claude-sonnet-5-6`, Mythos `claude-mythos-5-2`. Fable(`claude-fable-5-2`)은 기본 배분표에 없고, 칸에 직접 지정할 때만 쓴다. (소개 영상은 `code:4`와 `review`가 Fable이던 이전 배분표로 찍었다.)

그 모델에 접근할 수 없으면 `~/.config/herdr-orchestrate/config.sh`에 적는다(전체 항목은 스킬 폴더의 `config.sh`):

```bash
MODEL_OPUS=claude-opus-5-5       # Opus 5.6에 접근할 수 없으면
ALLOC_code_4="fable high"        # 배분표 칸 하나만 바꾸기 (ALLOC_<카테고리>_<난이도>, ALLOC_review)
ORCH_CODE_MODE=0                 # 실험적 코드모드를 쓸 수 없는 환경
```

설정은 `스킬 config.sh → ~/.config/herdr-orchestrate/config.sh → 프로젝트 .orch/config.sh → 환경변수` 순서로 읽고 뒤가 이긴다.

**Mythos**는 승인된 조직·계정만 쓸 수 있는 보안 전용 모델이라 기본으로 꺼져 있다(`ORCH_MYTHOS=0`, 이때 `sec:4`는 Opus xhigh). 승인된 계정이 있으면 `ORCH_MYTHOS=1`로 켜고, 계정 풀을 쓰면 `ORCH_MYTHOS_EMAILS` 또는 `ORCH_MYTHOS_ACCOUNTS`로 허용 계정을 정한다.

## 리뷰·검증 켜고 끄기

**설치할 때 고른다.** 터미널에서 `./install.sh`를 돌리면 출력 언어를 먼저 묻고, 리뷰 두 가지를 묻는다(Enter = 기본값, 재설치 때는 지금 값 유지):

```
Output language / 출력 언어 — installer, task board, stage names, orch.sh messages
  1) 한국어 (ko)   2) English (en)   3) auto — follow the locale / 로캘에 따라
리뷰어 — 일꾼이 끝낸 과제를 Opus xhigh 리뷰어가 따로 검토할까?
  1) 모든 과제 리뷰(권장)   2) 난이도 3 이상 과제만   3) 리뷰 끔
verify-law — 코딩 과제에 검증자·비판자·테스터를 따로 띄울까? (과제당 세션 2→4~5개)
  1) 코딩 난이도 3 이상(권장)   2) 코딩 난이도 4만   3) 끔
```

언어 기본값은 로캘(`LC_ALL`, `LC_MESSAGES`, `LANG`)이 `ko`로 시작하면 한국어, 아니면 영어다. 이전 버전에서 올리는 경우(사용자 설정 파일에 `ORCH_LANG`이 없음)에는 묻지 않고 한국어(`ORCH_LANG=ko`)를 그대로 둔다. 나중에 `/herdr-config lang en`으로 바꾼다.

묻지 않고 정하려면 `./install.sh --lang=ko --review=off --verify=4` (`--lang`: `ko` | `en` | `auto`, `--review`·`--verify`: `on` | `off` | `1`~`4` = 그 난이도 이상만), 기본값으로 가려면 `--yes`.

verify-law는 **코딩 과제(`code`, `sec`)에만** 걸린다. 문서·PPT·조사 과제는 리뷰어만 본다.

**설치 뒤에는 Claude Code에서 바로 바꾼다.**

```
/herdr-config                     지금 설정 보기
/herdr-config review off          리뷰어 끄기
/herdr-config review 3            난이도 3 이상 과제만 리뷰
/herdr-config verify off          verify-law 끄기
/herdr-config verify 4 --project  이 프로젝트만 코딩 난이도 4에 verify-law
/herdr-config lang en             영어 출력(lang ko: 한국어, lang auto: 로캘에 따라)
```

대화로 "리뷰 꺼", "이 프로젝트는 검증 생략해"라고 해도 지휘자가 같은 명령으로 바꾼다. 터미널에서는 `bash $S/bin/orch.sh config review off`(`$S`는 스킬 폴더, [사용 예](#사용-예) 참고). 과제별로 어떻게 적용되는지는 `orch.sh policy T1`, 꺼 둔 상태에서 한 과제만 리뷰하려면 `ORCH_REVIEW_FORCE=1 orch.sh review-claude …`.

## 과제 현황판

지휘를 시작하면 지휘자가 먼저 묻는다: **"과제 현황판도 같이 만들까?"**
- 좋다고 하면 `orch.sh board init`으로 판을 만든다. 싫다고 하면 `orch.sh board off`를 적어 그 프로젝트에서는 다시 묻지 않는다.
- 판은 폰에서도 읽히는 정적 HTML 한 장(`.orch/board/index.html`)이다.
- 판에 보이는 것:
  - 완료·진행·대기 수와 진척 막대
  - 칸반(대기 → 개발·수정 → 테스트·검토 → 합침)
  - 진행 중 과제의 단계·배분·모델·계정
  - 최근 합친 과제, `.orch/BACKLOG.md` 대기열
  - 계정 풀을 쓰면 계정 사용량
- 단계는 색만이 아니라 모양(● ◆ ■ ○ ✓)과 글로 구분한다.
- **진행 중인 과제마다 상태**를 하나 붙여, 멈춘 건지 끝난 건지 다른 과제를 기다리는 건지 바로 보이게 한다.
  - ▶ **일하는 중**: 그 과제의 일꾼 탭이 바쁘다(herdr `working`). 일꾼이 지금 하는 일도 한 줄로 보인다.
  - ✓ **끝남**: 일꾼이 쉬고 있고, 단계를 적은 뒤에 인계·결과 파일(`.orch/handoff/`, `.orch/verify/results/`, `.orch/review/`)이 커밋됐다. 지휘자가 받아 가기를 기다린다. 커밋 제목('DONE')에는 기대지 않는다.
  - ⏸ **기다림**: 단계가 `대기 — <까닭>`(영어 `waiting — <reason>`)이거나, BACKLOG 줄에 '…뒤'(영어 'after …')가 있거나, 같은 과제의 verify-law 역할(테스터 등)이 일하는 중이다. 까닭에 적힌 과제 번호도 같이 보인다.
  - ⚠ **멈춤 의심**: 일꾼이 쉬는데 인계가 없다, 허락 창에서 멈췄다, 일하는 중인데 화면이 15분째 그대로다(`BOARD_FROZEN_MIN`), 또는 탭도 인계도 없다.
  - 과제마다 단계 막대(개발 → 테스터 → 검증 → 합침), 이 단계에 머문 시간, 마지막 커밋 시각도 붙는다.

**저절로 갱신된다.**
- 일꾼을 띄우면 "개발 중", 리뷰어를 띄우면 "검증자 검토", 병합하면 "합침"으로 적고 판을 다시 만든다.
- 그 밖의 단계(수정 중, 테스터 확인, 대기 — 까닭)는 지휘자가 `orch.sh stage T1 "수정 중"`으로 적는다. 대기는 `대기 — T3 병합 뒤`처럼 까닭을 같이 적어야 판에서 무엇을 기다리는지 보인다.
- 영어 단계 이름도 받는다(섞어 써도 된다): `developing`(개발 중), `fixing`(수정 중), `tester check`(테스터 확인), `verifier review`(검증자 검토), `waiting — <reason>`·`waiting: <reason>`(대기), `merged`(합침). 실행기가 스스로 적는 단계는 출력 언어(`ORCH_LANG`)를 따른다.
- 맥은 launchd, 리눅스는 crontab으로 2분마다 다시 만들고, 페이지도 2분마다 새로 고친다. 윈도우에서는 단계가 바뀔 때만 다시 만든다.
- 보고 있는 화면이 오래됐으면(기본 10분) "⚠ 오래된 화면 — 47분 전에 만든 판이다"라고 알린다. 판을 열어 둔 폰이 오프라인이 돼도 마지막 화면이 그대로 남고 이 경고가 뜬다.

```bash
.orch/bin/orch.sh board            # 지금 상태(켬 / 끔 / 아직 안 정함)
.orch/bin/orch.sh board init       # 켜고 만들고 주기 갱신 등록, 보는 주소 출력
.orch/bin/orch.sh board share on   # 공유용 판도 만든다(아래)
.orch/bin/orch.sh board off        # 끄고 주기 갱신 해제(다시 안 물음)
.orch/bin/orch.sh stage T1 "테스터 확인" "opus xhigh"
```

**공유하기(선택).** 전체 판에는 과제 제목, 대기열 글, 일꾼이 하는 일, 모델과 계정 사용량이 들어 있다. 다른 사람에게 진행을 보여 줄 때는 따로 만드는 공유용 판을 쓴다. 과제 번호, 정해진 단계 이름, 상태, 개수, 만든 때만 들어간다.
- `orch.sh board share on`: 별도 폴더 `.orch/board-share/`에 만든다. 그 폴더를 내보내도 전체 판은 나가지 않는다. 웹 서버를 설정해 두었으면(아래) `<세션명>-share`로 링크한다.
- `orch.sh board share only`: 위와 같고, 전체 판의 웹 링크를 빼서 로컬 파일로만 둔다.
- `orch.sh board share off`: 공유용 판과 링크를 지운다.
- 과제 번호는 그대로 보이니 번호에 비공개 내용을 넣지 않는다. 로그인 기능은 없어서 주소를 열 수 있는 사람은 누구나 본다.

**웹으로 보기(선택).**
- 이미 돌고 있는 웹 서버가 있으면 `~/.config/herdr-orchestrate/config.sh`에 두 값을 적는다.
  - `BOARD_LINK_DIR=<그 서버가 내보내는 폴더>`
  - `BOARD_URL=<서버 주소>`
- 그러면 `board init`이 그 폴더 안에 `<세션명>` 링크를 걸고, 판 주소를 `<BOARD_URL>/<세션명>/`으로 알려 준다.
- 서버가 없으면 판 파일을 브라우저로 바로 열면 된다. 잠깐 띄워 보려면 `python3 -m http.server -d .orch/board 8080`.

## 선택 기능: 계정 여러 개(계정 풀)

계정이 하나면 아무것도 안 해도 된다. 일꾼은 기본 `~/.claude` 계정으로 뜬다. 5시간·주간 전체 한도에 걸리면 리셋을 기다린다. (Fable로 지정한 과제는 Fable 한도만 걸렸을 때 Opus xhigh로 이어서 한다.)

한 기기에서 Claude 계정을 정당하게 여러 개 쓴다면(예: 개인 계정과 회사·팀 계정), 실행기가 일꾼마다 여유가 있는 계정을 고르고 프로젝트를 한 계정에 묶어 둘 수 있다. 쓸 권한이 있는 계정만 쓰고, 계정마다 약관을 지킨다(예: 회사 프로젝트는 `ORCH_ACCOUNT`로 회사 계정에 묶는다).

```bash
mkdir -p ~/.claude-accounts/work
CLAUDE_CONFIG_DIR=~/.claude-accounts/work claude     # 안에서 /login
bash $S/bin/orch.sh usage refresh                     # $S = 스킬 폴더(사용 예 참고)
```

`~/.claude-accounts/` 아래에 로그인된 계정이 하나라도 있으면 풀이 자동으로 켜진다(`ORCH_POOL=auto`). 켜지면:
- 일꾼마다 계정별 5시간·주간·Fable 사용률(`/usage`와 같은 출처, 10분 캐시)을 읽고, 상한(5시간 90%·주간 95%·Fable 95%) 안의 계정 중 **주간 리셋이 가장 빠른 계정부터** 쓴다.
- Fable을 쓰는 칸이 있으면 `ORCH_FABLE_RESERVE=70`으로 Fable이 남은 계정의 주간 몫을 남겨 둘 수 있다(기본 꺼짐).
- 한도에 걸리면 그 계정을 리셋 시각까지 빼고 다른 계정으로 이어서 띄운다.
- 프로젝트 config에 `ORCH_ACCOUNT=<이름>`을 적으면 그 프로젝트를 한 계정에 묶는다. 일꾼과 리뷰어는 그 계정에서만 뜨고 다른 계정으로 옮기지 않는다(Fable 한도면 같은 계정의 Opus로 넘어가고, 그 밖의 한도는 리셋을 기다린다). `ORCH_POOL=0`이면 풀을 끈다. 폴더 위치는 `ORCH_ACCOUNTS_DIR`로 바꾼다.
- 상태줄(선택): `python3 $S/bin/install_statusline.py`로 모든 계정 설정에 사용량 상태줄을 등록한다(기존 값은 백업).

## 제거

플러그인: Claude Code에서 `/plugin`을 열어 **Installed** 탭에서 지우거나, 터미널에서:

```bash
claude plugin uninstall herdr-orchestrate-kit@herdr-orchestrate-kit
claude plugin marketplace remove herdr-orchestrate-kit     # 선택: 마켓플레이스도 뺀다
```

그 전에 과제 현황판을 쓰는 프로젝트마다 `.orch/bin/orch.sh board off`를 돌려 주기 갱신을 해제한다. 플러그인을 지워도 설정과 계정 풀 상태는 남는다. 같이 지우려면 `rm -rf ~/.config/herdr-orchestrate ~/.claude/orch-state ~/.claude/orch-probe`.

직접 설치한 경우:

```bash
./uninstall.sh            # 스킬 두 개와 /herdr-config를 ~/.claude/skill-backups/로 옮기고, 현황판 주기 갱신을 해제
./uninstall.sh --purge    # + 사용자 설정(~/.config/herdr-orchestrate)과 계정 풀 상태(~/.claude/orch-state)
```

herdr는 지우지 않는다(`brew uninstall herdr` 또는 `~/.local/bin/herdr` 삭제). 프로젝트의 `.orch/` 폴더도 그대로 둔다.

## 파일

```
.claude-plugin/
  plugin.json                 Claude Code 플러그인 정보
  marketplace.json            플러그인 하나짜리 마켓플레이스(/plugin marketplace add kjy7097/herdr-orchestrate-kit)
install.sh / uninstall.sh     직접 설치(~/.claude/skills, ~/.claude/commands에 복사) / 제거
docs/video/                   소개 영상(mp4)과 대표 장면
video/                        소개 영상 원본(HyperFrames 프로젝트)
commands/herdr-config.md      /herdr-config 슬래시 명령(리뷰·verify-law·출력 언어)
skills/herdr-orchestrate/
  SKILL.md                    지휘자 운영법
  config.sh                   모델 ID·배분표·선택 기능 기본값
  bin/orch.sh                 공용 실행기
  bin/taskboard.py            과제 현황판 생성기(선택)
  bin/pool.py                 계정 풀(선택)
  bin/usage_api.py            계정별 사용량 읽기(API)
  bin/usage_probe.py          계정별 사용량 읽기(/usage 화면, API가 안 될 때)
  bin/statusline.py           상태줄(선택)
  bin/install_statusline.py   상태줄 등록(선택)
  templates/                  프로젝트 .orch/ 뼈대(config.sh, shim, WORKER.md·WORKER.en.md, 폴더 신뢰 등록)
skills/verify-law/
  SKILL.md                    검증 법전 운영법
  templates/                  .orch/verify/README.md와 역할별 지시서 틀
```

## 라이선스

MIT. 전문은 [LICENSE](LICENSE)에 있다.
