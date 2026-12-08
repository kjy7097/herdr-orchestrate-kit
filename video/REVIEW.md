# REVIEW — herdr-orchestrate-kit 소개 영상 (85.8 s, 1920x1080, 30 fps)

## 만든 방식
- HyperFrames CLI 0.10.22(플러그인 0.10.23이 고정한 CLI가 npm에 아직 없어 사용자 승인으로 0.10.22 사용). 텔레메트리 끔.
- 스토리 B "구조도가 자란다"(사용자 선택). A·C는 STORYLINES.md에만 있다.
- 실제 화면: 이 맥에서 herdr 세션 `demo`에 일꾼 3개(T1·T2 Opus medium, T3 Sonnet high)를 실제로 돌려 `herdr session attach`를
  가상 터미널(pyte)로 녹화, 원격 장면은 `herdr --remote localhost --session demo`(실제 SSH)로 녹화. 병합 커밋 해시도 실제 값.
- 개인정보: 녹화 텍스트 단계에서 사용자명·호스트명·작업 경로·상태줄 계정·팀 이름·계정 등급 표시를 치환하고, 민감 문자열 검사 0건 확인 후 렌더.
- 음악·효과음: 코드로 합성(tools/music.py: numpy 합성 → ffmpeg loudnorm −15 LUFS, TP −1.5).
  스킬 기본값(카탈로그 음악)과 다르다. 소리는 측정만 했고 들어 보지 않았다.
- 폰트: Pretendard(SIL OFL 1.1, assets/fonts), JetBrains Mono(번들).

## 2차 수정 (사용자: "리뷰어 검증 쪽 구조는 영상에 없네?")
- 리뷰어 장면 뒤에 verify-law 구조 장면(55.5–72.8 s)을 넣고, 토글을 review·verify 두 개로 늘렸다. 병합·엔드카드는 13.8 s 뒤로.
- 흐름은 skills/verify-law/SKILL.md 그대로(역할 넷, REVISE·보완 최대 3회, laws/ 승격). 데모 과제는 code:1이라 실제로는 verify-law가 걸리지 않으므로 "코딩 난이도 3·4"로 명시했다.

## 측정
- `check`: 오류 0. 남긴 경고 3: 서브컴포지션 안 비디오 data-start 기준 모호(board가 0초 시작이라 로컬=전역, 의도), 한 파일 타임드 요소 9개(카메라가 한 판을 도는 형식이라 의도).
- `audio`: 85.8 s 스테레오 음악 감지, 경고 없음.
- 렌더 ffprobe: 85.800 s, 1920x1080, 오디오 있음. `check` 레이아웃·대비·가독성 경고 0.

## 가장 약한 장면과 더 할 것
- 30–42 s herdr 창: 실제 화면이라 글자가 작아 내용은 못 읽고 "일하는 모습"만 전달된다. 시간이 더 있으면 한 탭으로 펀치인.
- 음악은 단순한 합성음이다. 카탈로그 음악이나 직접 고른 곡으로 바꾸면 좋아진다(assets/audio/soundtrack.wav 교체).
- 미리보기(Studio)는 이 맥 화면에서만 열려 원격 사용자를 위해 띄우지 않았다.
