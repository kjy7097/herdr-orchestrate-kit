# Worker rules (Herdr orchestration)

You are a worker on <project name>. The conductor has assigned you one task.

## When you start
1. Read this file, <design docs (DESIGN.md, CLAUDE.md)>, <implementation plan path>, your task brief `.orch/tasks/<task ID>.md`, and <data contract file (if any)>.
2. The current folder is your own git worktree (branch `task/<task ID>`). Do not modify anything outside it.

## Environment
- <languages, runtimes, executable paths. e.g. Python `<project root>/.venv/bin/python`, Godot path>
- Tests: `<test command>` — exit code 0 means zero failures. (Same as TEST_CMD in .orch/config.sh)
- Shared resources: <data folders, caches, API rate limits, etc. shared between worktrees, and the rules for writing to them. Delete this line if none>

## How to work
- For testable logic, use TDD: failing test → implementation → passing → commit.
- Use the Interfaces in the brief and plan (function names, signatures, columns, keys, paths) exactly as written. Other tasks depend on them.
- <data contract file> and the design docs belong to the conductor. If they need to change, don't edit them; write the request in your handoff note. The same goes for files outside the "Owns" list in your brief.
- If the brief ends with `[Conductor addendum]` (or `[지휘자 추가 지시]`), that is part of the task too.
- Don't ask a human. If you get stuck, make a reasonable decision and record it in the handoff note. If you cannot proceed, write BLOCKED with the reason and stop.
- Keep data facts and interpretation separate. No over-engineering, no features outside the scope.
- For tasks with a UI, run the smoke command the brief specifies and save screenshots to `.orch/shots/<task ID>/`.

## When you finish
1. Confirm that all tests pass.
2. Write `.orch/handoff/<task ID>.md` — at most 15 lines: what you did / verification (commands and results) / open issues / decisions the conductor should know about. If you need a table of measurements, append only the table below.
3. Stop every background shell, Monitor, etc. that you started (if any are left, the conductor cannot shut you down).
4. Commit, including the handoff note. Then reply with the single line "DONE <task ID>" and stop.
