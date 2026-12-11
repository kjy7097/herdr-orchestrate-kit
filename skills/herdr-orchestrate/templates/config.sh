# herdr-orchestrate 프로젝트 설정. 공용 실행기(~/.claude/skills/herdr-orchestrate/bin/orch.sh)가 읽는다.
# 모델 ID·배분표·계정 풀 같은 전역 값은 스킬의 config.sh(또는 ~/.config/herdr-orchestrate/config.sh)에 있다.
# 여기에 같은 이름을 적으면 이 프로젝트에서만 그 값을 쓴다.
SESSION=@SESSION@                  # 이 프로젝트 전용 herdr named session
ROOT=@ROOT@                        # 메인 저장소
WTROOT=$ROOT-wt                    # 일꾼 worktree 상위 폴더
BASE=main                          # 병합 대상 브랜치
TEST_CMD=""                        # 리뷰어가 돌릴 테스트 명령. 예: "$ROOT/.venv/bin/python -m pytest -q", "tools/test.sh"
# 리뷰어가 특히 볼 것(영문). 예: "data/metric errors that would silently skew analysis", "game rule errors vs DESIGN.md, nondeterminism, stuck states"
REVIEW_FOCUS="correctness bugs (especially errors that would silently produce wrong results), constraint violations"
# HERDR=/opt/homebrew/bin/herdr    # 비우면 PATH, /opt/homebrew/bin, ~/.local/bin 순서로 찾는다
# WORKSPACE=w1
# REVIEW_WAIT=1                    # 0이면 review-claude가 띄우고 바로 반환(그 뒤 'orch.sh handoff T'로 확인)
# REVIEW_EXTRA=""                  # 리뷰 프롬프트에 덧붙일 요구(영문). 예: "Write the review in Korean."
# ORCH_ACCOUNT=<계정>              # 계정 풀을 쓸 때 이 프로젝트를 한 계정에 고정(한도에 걸리면 리셋을 기다림)
# ALLOC_code_4="opus xhigh"        # 이 프로젝트만 배분표 칸 바꾸기
# wt_force_rm() { rm -rf "$1"; }   # merge 때 worktree가 안 지워지면 쓸 함수(예: 도커로 root 파일 지우기)
# BOARD=                           # 과제 현황판: on/off(비우면 지휘자가 처음에 묻는다). 'orch.sh board init|off'가 적는다
# BOARD_TITLE="내 프로젝트"         # 현황판 제목(기본 폴더 이름)
