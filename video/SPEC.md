GOAL:    보는 사람이 "Claude 하나가 지휘하고, 일꾼은 herdr 탭에서 따로 돌고, 나는 어디서든 본다"를 이해하고 설치 한 줄을 기억한다.
OUTPUT:  HyperFrames, 1920 x 1080, 30 fps
TIME:    85.8 s x 30 = 2574 frames. Music 96 BPM → 18.75 frames per beat; bar = 75 frames (2.5 s).
LOOK:    ground #E8ECF1 flat + 1.2% grain (SVG noise); ink #15202B; accent #FF5A1F only on: the typed command, the highlighted
         allocation cell, the PASS stamp, the end-card name. Secondary ink #5B6675 for wire labels.
         Display: Pretendard Bold 64 px, tracking -2%, one line at a time, left-aligned at x=120 in the caption band y=900-1000.
         Body labels: Pretendard SemiBold 34 px. Code/commands: JetBrains Mono 30 px (Latin only; Korean code text uses Pretendard).
         Medium: drafting board. Boxes are white #FFFFFF cards with 3 px ink stroke, radius 16, hard offset shadow 0 8px 0 rgba(21,32,43,.14).
         Wires are 3 px ink lines drawn on (stroke-dashoffset), joints are 10 px ink dots. No blur shadows, no gradients.
OBJECTS: 지휘자 Claude (card with a prompt line and blinking-free caret), 과제 태그 T1/T2/T3 (card with mono id + label + 배분),
         orch.sh (rounded node with mono name), 배분표 (real table from SKILL.md: 7 rows x 4 levels), herdr 창 (real captured herdr UI
         inside a window frame with a title bar "herdr · demo"), worktree rails (ink lines labelled task/T1..T3 in mono),
         노트북 (laptop drawn as ink outline: screen bezel 18 px, hinge, base trapezoid) with real remote footage inside,
         리뷰어 node, PASS stamp (accent, rotated -8°), /herdr-config line with a switch, main rail with merge commits.
MOTION:  enter = expo.out 0.6 s (18 f); move/camera = power2.inOut 0.9 s (27 f); exit = power3.in 0.35 s (10 f).
         Wire draw = power1.inOut 0.5 s. Stagger: list items 3 f; words 3 f. Captions: per-word blur 6→0 + opacity, 0.13 s, 2 f apart.
         Stamp: back.out(1.6) scale 1.4→1 in 9 f (position/scale only). No floating/breathing loops.
SHOTS:
  1  0-165    HOOK. Real herdr footage fills frame (3x speed). Caption "Claude 일꾼 셋이 동시에 일한다" (accent: 동시에) lands at f12.
              Sound: music enters on bar. Hand-off: footage window scales 1→0.42 and carries to the herdr slot (f150-180), blur 6 px mid-move.
  2  165-360  CONDUCTOR. Camera on left third. 지휘자 card draws in (f170-190); prompt types "> 이 계획 herdr로 해" (f200-245, ticks).
              Caption "시작은 한 마디". Hand-off: three wires shoot right from the card.
  3  360-600  TASKS. Wires draw to T1/T2/T3 tags stacked vertically at x≈780 (stagger 6 f). Each tag shows 배분 (code:1, code:1, doc:1).
              Caption "지휘자가 과제를 나누고 배분을 적는다".
  4  600-870  ORCH. orch.sh node drops onto the wires; the 배분표 grows from the node (rows stagger 3 f). Cells code·1 and doc·1 light in accent
              one after another, then code·4 → Fable high. Caption "orch.sh가 배분대로 모델을 고른다". Table collapses back into the node (f840-870).
  5  870-1260 HERDR. Camera moves right. herdr window (real footage, 3x) is the hero (≥55% width). Under it three worktree rails task/T1..T3.
              Captions "탭마다 일꾼 하나, worktree 하나" then "실제 화면 · 3배속".
  6  1260-1530 REMOTE. Camera pans right to a laptop; command types "herdr --remote me@workpc --session demo" (accent), then the laptop
              screen plays the real remote-attach footage. Caption "다른 PC에서 그대로 들여다본다".
  7  1530-1665 REVIEW. Camera pulls back (0.85). Handoff pulses on the rails into 리뷰어 (Fable high); PASS stamp lands. Caption "끝난 과제는 리뷰어가 따로 본다".
  8  1665-2050 VERIFY-LAW. Camera to the lower-left board (0.92). The verify-law structure grows one role at a time, as in skills/verify-law:
              검증자(plans/T.md) → 비판자(critic/T.md), REVISE loop (최대 3회), PASS → laws/L-001.md;
              개발자(검증안은 못 본다) → 테스터(results/T.md) ← 통과된 검증안; 테스터 → 검증자 검토; 합격 → 병합 + 법으로 승격, 불합격 → fail/T-r1.md 보완 loop (최대 3회).
              Captions "코딩 난이도 3·4는 검증 역할을 따로 띄운다" / "역할마다 새 탭, 파일로만 주고받는다" / "통과한 검증안은 법(laws/)으로 쌓인다".
  9  2050-2180 TOGGLES. "/herdr-config review off" (switch flips off) and "/herdr-config verify 4". Caption "리뷰·검증은 켜고 끈다".
 10  2184-2364 MERGE. Verify board fades; camera to main rail; three real commits print. Caption "병합하면 main에 셋 다".
 11  2364-2574 END. Name per letter, "./install.sh", "맥 · 리눅스 · 윈도우". Hold 2.5 s+.
BANNED:  dark void ground; glow/neon/particles; purple/blue gradients; glass cards; cream paper + serif + mono caps labels; everything centred
         (captions are left-aligned); every element fading up; text moving while read; corner labels/brackets/HUD; three cards in a row
         (tasks are a vertical branch, not a row); title over a dimmed screenshot (captions sit on the ground band, not over footage);
         docked logo; breathing loops.
QA:      f20 (hook footage + caption readable), f300 (prompt typed), f540 (three tasks wired), f760 (table with highlighted cell),
         f1100 (herdr window real footage + rails), f1450 (laptop with remote footage + command), f1620 (PASS), f1940 (verify-law full structure), f2120 (two toggles),
         f2270 (merge commits), f2550 (end card readable). No sensitive strings in any footage frame.
