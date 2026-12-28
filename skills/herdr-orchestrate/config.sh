# herdr-orchestrate 전역 설정(모델·배분·선택 기능). orch.sh가 시작할 때 읽는다.
# 읽는 순서(뒤가 이긴다): 이 파일 → ~/.config/herdr-orchestrate/config.sh(있으면) → 프로젝트 .orch/config.sh → 환경변수.
# 이 파일을 직접 고쳐도 되지만, 재설치하면 덮인다. 바꿀 값만 ~/.config/herdr-orchestrate/config.sh 에 적는 것을 권한다.
# 모든 값은 ${이름:-기본값} 꼴이라 환경변수로 먼저 준 값이 있으면 그것을 쓴다.

# ---- 모델 ID ---------------------------------------------------------------
# 배분표는 fable·mythos·opus·sonnet 네 "등급" 이름으로 적혀 있고, 실제로 띄울 모델 ID는 여기서 정한다.
# 기본 배분표는 opus·sonnet만 쓴다(sec:4는 mythos). 그 모델에 접근할 수 없으면 쓸 수 있는 모델로 바꾼다. 예) MODEL_OPUS=claude-opus-5-5
MODEL_FABLE=${MODEL_FABLE:-claude-fable-5-2}
MODEL_MYTHOS=${MODEL_MYTHOS:-claude-mythos-5-2}
MODEL_OPUS=${MODEL_OPUS:-claude-opus-5-6}
MODEL_SONNET=${MODEL_SONNET:-claude-sonnet-5-6}

# ---- 배분표 덮어쓰기 ---------------------------------------------------------
# 기본 배분표(SKILL.md 1절)를 칸 단위로 바꾼다. 값은 "<등급> <effort>" (등급: fable|mythos|opus|sonnet, effort: low|medium|high|xhigh)
# 변수 이름: ALLOC_<카테고리>_<난이도>, 리뷰는 ALLOC_review, 보안 리뷰는 ALLOC_review_sec
# ALLOC_code_4="opus xhigh"        # 예: 코딩 4를 Opus xhigh로
# ALLOC_review="opus high"         # 예: 리뷰를 Opus high로
# ALLOC_doc_1="sonnet medium"

# ---- Mythos(보안·방어 전용) ---------------------------------------------------
# Mythos는 승인된 조직·계정만 쓸 수 있다. 0(기본)이면 sec:4·review-sec가 Opus xhigh로 뜬다.
ORCH_MYTHOS=${ORCH_MYTHOS:-0}
# 계정 풀을 쓸 때 Mythos를 띄워도 되는 계정. 둘 다 비우면 풀의 모든 계정을 허용한다.
ORCH_MYTHOS_EMAILS=${ORCH_MYTHOS_EMAILS:-}        # 로그인 메일, 공백으로 구분
ORCH_MYTHOS_ACCOUNTS=${ORCH_MYTHOS_ACCOUNTS:-}    # 계정 폴더 이름(default 또는 $ORCH_ACCOUNTS_DIR 아래 이름), 공백으로 구분

# ---- 계정 풀(선택 기능) -------------------------------------------------------
# auto(기본): $ORCH_ACCOUNTS_DIR 에 로그인된 계정이 하나라도 있으면 켜고, 없으면 기본 ~/.claude 계정 하나로만 돈다.
# 1: 켬, 0: 끔. 켜면 일꾼마다 계정별 5시간·주간·Fable 사용률을 읽어 여유 있는 계정에 배치한다(README 참고).
ORCH_POOL=${ORCH_POOL:-auto}
ORCH_ACCOUNTS_DIR=${ORCH_ACCOUNTS_DIR:-$HOME/.claude-accounts}   # 계정마다 폴더 하나(CLAUDE_CONFIG_DIR로 쓴다)
# ORCH_POOL_EXCLUDE="계정1 계정2"   # 풀에서 뺄 계정 폴더 이름
# ORCH_MAX_SESSION=90 ORCH_MAX_WEEK=95 ORCH_MAX_FABLE=95 ORCH_FABLE_RESERVE=0 ORCH_USAGE_TTL=600

# ---- 리뷰·검증 켜고 끄기 -------------------------------------------------------
# 보통은 여기를 고치지 않는다. 설치할 때 고르고, 그 뒤에는 Claude에서 /herdr-config 또는 'orch.sh config'로 바꾼다.
# 리뷰어(review-claude, Codex review): 1 켬 / 0 끔. 끄면 review-claude가 리뷰어를 띄우지 않고 'VERDICT: SKIPPED'를 낸다.
ORCH_REVIEW=${ORCH_REVIEW:-1}
ORCH_REVIEW_MIN=${ORCH_REVIEW_MIN:-1}            # 이 난이도 이상 과제만 리뷰(예: 3이면 code:3·4만). 지시서 배분 줄 기준
# verify-law(검증자·비판자·테스터): 1 켬 / 0 끔. 지휘자가 'orch.sh policy T'로 확인하고 따른다.
ORCH_VERIFY_LAW=${ORCH_VERIFY_LAW:-1}
ORCH_VERIFY_LAW_MIN=${ORCH_VERIFY_LAW_MIN:-3}    # 이 난이도 이상 과제에만 verify-law
ORCH_VERIFY_LAW_CATS=${ORCH_VERIFY_LAW_CATS:-code sec}   # verify-law를 거는 카테고리(코딩 과제만: code, sec)
# 한 번만 설정을 무시하고 리뷰하려면: ORCH_REVIEW_FORCE=1 orch.sh review-claude …

# ---- 과제 현황판(선택) ---------------------------------------------------
# 프로젝트마다 지휘를 시작할 때 "현황판 같이 만들까?"를 묻고, 답은 그 프로젝트 .orch/config.sh에 BOARD=on/off로 남는다.
# 판은 $ROOT/.orch/board/index.html. 웹으로 보려면 아래 두 값을 ~/.config/herdr-orchestrate/config.sh에 적는다:
# BOARD_LINK_DIR=""                # 웹 서버가 내보내는 폴더 — 'board init'이 그 안에 <세션명> 링크를 건다
# BOARD_URL=""                     # 그 서버 주소(예: https://내-서버:8080) — 판 주소는 $BOARD_URL/<세션명>/
# 공유용 판(BOARD_SHARE=on|only)은 'orch.sh board share'가 프로젝트 .orch/config.sh에 적는다
BOARD_INTERVAL=${BOARD_INTERVAL:-120}   # 주기 갱신·페이지 새로 고침 간격(초). 맥 launchd, 리눅스 crontab

# ---- 출력 언어 -------------------------------------------------------------
# 사람이 읽는 출력(설치 질문, orch.sh 안내·오류, 현황판, 단계 이름)의 언어. ko | en | auto
# auto: LC_ALL → LC_MESSAGES → LANG가 ko로 시작하면 ko, 아니면 en. 설치할 때 고르고, 나중에는 /herdr-config lang en 으로 바꾼다.
ORCH_LANG=${ORCH_LANG:-auto}

# ---- 그 밖 ---------------------------------------------------------------
ORCH_CODE_MODE=${ORCH_CODE_MODE:-1}        # 1: 코드를 고치는 일꾼에 CLAUDE_CODE_EXPERIMENTAL_CODE_MODE=1 (안 되는 환경이면 0)
ORCH_MIN_FREE_GB=${ORCH_MIN_FREE_GB:-3}    # 이 기기 사용 가능 메모리가 이보다 적으면 새 일꾼을 띄우지 않는다(0이면 끔)
CODEX_MODEL=${CODEX_MODEL:-gpt-6.2-astra}  # 'orch.sh review'(Codex 리뷰어, 선택)에 쓸 모델
