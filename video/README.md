# 소개 영상 원본 (HyperFrames)

`../docs/video/herdr-orchestrate-kit.mp4`(86초, 1920x1080)를 만든 [HyperFrames](https://github.com/heygen-com/hyperframes) 프로젝트다.

- `tools/gen.py`: `index.html`, `compositions/board.html`, `compositions/endcard.html`을 만든다. 장면·자막·시간은 여기서 고친다.
- `tools/music.py`: 음악·효과음을 합성해 `assets/audio/soundtrack.wav`를 만든다(numpy, ffmpeg 필요). 용량 때문에 wav는 저장소에 넣지 않았다.
- `assets/footage/`: 실제 herdr 세션(일꾼 3개)과 `herdr --remote` 원격 접속을 녹화한 화면. 사용자·기기 이름, 경로, 계정 표시는 가렸다.
- `SPEC.md`(장면별 설계), `STORYLINES.md`(고른 스토리와 안 고른 안), `REVIEW.md`(검수 기록).
- 폰트: Pretendard(SIL OFL 1.1, `assets/fonts/OFL-Pretendard.txt`), JetBrains Mono(HyperFrames 번들).

다시 렌더하기(Node 22.19+, FFmpeg):

```bash
cd video
python3 tools/gen.py
python3 tools/music.py            # numpy가 있는 파이썬으로
npx --yes hyperframes@0.10.22 render --quality delivery -o renders/herdr-orchestrate-kit.mp4
```
