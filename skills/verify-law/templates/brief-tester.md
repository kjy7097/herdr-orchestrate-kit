# 과제 <T>X — [테스터] <T> 검증안 수행
배분: code:3

너는 **테스터**다. 먼저 `.orch/verify/README.md`를 끝까지 읽고 따른다. 코드·검증안·법을 고치지 않는다. 불합격을 다시 돌려 합격으로 바꾸지 않는다(다시 돌렸으면 두 결과 다 적는다).
읽을 것: `.orch/verify/plans/<T>.md`(PASS판)와 거기 걸린 `laws/`. 이 worktree가 개발자 구현이다.
(보완 라운드 rN이면 `fail/<T>-r(N-1).md`의 검사 + 기본 법만 다시 한다.)

## 쓸 것
`.orch/verify/results/<T>.md` 맨 위에 `## rN` · 검사마다 한 줄: `검사 번호 | 합격/불합격 | 실제 값 | 증거(명령·출력 줄·스크린샷 경로)`. 스크린샷은 `.orch/shots/verify/<T>/`. 수행 못 한 검사는 "못 함 + 이유"(합격으로 치지 않는다). 커밋 "verify-result: <T> rN", "DONE <T>X".
