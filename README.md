# herdr-orchestrate-kit

**English** | [한국어](README.ko.md)

A pair of Claude Code skills that turn one Claude Code session into a **conductor**: it splits a project into tasks and runs a team of **Claude workers** in parallel, each in its own [Herdr](https://herdr.dev) terminal tab.

- **herdr-orchestrate**: the conductor's playbook (`SKILL.md`) and a shared runner, `orch.sh`. You tag each task with `category:difficulty` (e.g. `code:4`). The runner picks the model and effort, launches the worker, isolates each task in its own git worktree, and drives it through handoff → review → merge. When a worker hits a usage limit, it is restarted on another account or model automatically.
- **verify-law**: a review protocol for tasks where correctness matters (for example, coding tasks at difficulty 3–4). A verifier, a critic and a tester run as separate sessions from the developer and talk to each other only through files. Approved verification plans are kept as "laws" (`laws/`) and reused on later tasks. herdr-orchestrate calls it when needed.
- **Task board (optional)**: at the start of a project, the conductor asks whether you want one. If you say yes, progress is published as a single web page that also reads well on a phone, and it updates itself whenever a worker starts, a review runs or a task is merged.

> **Language:** installer prompts, `orch.sh` messages, the task board and stage names come in English or Korean. The installer asks first (default: your locale); change it later with `/herdr-config lang en` (or `ko`, `auto`), or set `ORCH_LANG` in the environment.

## Intro video

https://github.com/user-attachments/assets/bab0ec97-1352-444c-9137-93e239617f89

86 seconds. It shows three real herdr workers running at the same time, watching them from another PC with `herdr --remote`, the reviewer and verify-law (verifier, critic, developer, tester) setup, toggling features with `/herdr-config`, and the final merge. ([Download the mp4](docs/video/herdr-orchestrate-kit.mp4))

| 0:00 Live workers | 0:56 verify-law structure |
|---|---|
| ![](docs/video/poster.jpg) | ![](docs/video/verify-law.jpg) |

The video source (a HyperFrames project) lives in [`video/`](video/).

## How it works

### Architecture

```mermaid
flowchart TB
    U([User]) -->|"run this with herdr"| C

    subgraph CC["Claude Code"]
        C["Conductor session<br/>(herdr-orchestrate skill)"]
    end

    C -->|"plan & split tasks<br/>brief .orch/tasks/T.md"| O

    subgraph SK["skills/herdr-orchestrate (skill folder)"]
        O["bin/orch.sh<br/>shared runner"]
        CFG["config.sh<br/>model IDs · allocation table · optional features"]
        P["bin/pool.py<br/>account pool (optional)"]
        CFG -.-> O
        O -.->|only with multiple accounts| P
    end

    UCFG["~/.config/herdr-orchestrate/config.sh<br/>user overrides"] -.-> O
    PCFG["project .orch/config.sh<br/>session name · TEST_CMD"] -.-> O

    O -->|"pane run / send-text"| H

    subgraph H["herdr session (one per project)"]
        W1["Tab: worker T1<br/>code:4 → Opus xhigh"]
        W2["Tab: worker T2<br/>doc:2 → Opus medium"]
        R1["Tab: reviewer<br/>review → Opus xhigh"]
    end

    subgraph G["git repository"]
        M[("main")]
        WT1[("worktree task/T1")]
        WT2[("worktree task/T2")]
    end

    W1 --> WT1
    W2 --> WT2
    R1 -.->|"reads diff, writes .orch/review/T.md"| WT1
    WT1 -->|"handoff commit → review PASS → merge --no-ff"| M
    WT2 --> M

    P -.->|"5-hour · weekly · Fable usage"| ACC["~/.claude<br/>~/.claude-accounts/*"]
```

### Lifecycle of a single task

```mermaid
sequenceDiagram
    participant C as Conductor
    participant O as orch.sh
    participant W as Worker (herdr tab)
    participant R as Reviewer (herdr tab)
    C->>C: Write brief tasks/T.md (allocation: code:4)
    C->>O: wt T → pane → worker auto
    O->>W: Pick model, effort & account, start claude, hand over the task
    C->>O: watch T (in background)
    loop every 30 s
        O->>W: Check the screen — on a usage limit, stop and resume on another account/model
    end
    W-->>O: Commit handoff note (.orch/handoff/T.md)
    C->>O: review-claude T
    O->>R: Run review
    R-->>C: VERDICT: PASS / FIX
    alt FIX
        C->>O: Re-run a worker in the same worktree (max 2 rounds)
    else PASS
        C->>O: merge T → run the full test suite on main
    end
```

### verify-law (for tasks where correctness matters)

```mermaid
flowchart LR
    V["Verifier<br/>plans/T.md"] --> K["Critic<br/>critic/T.md"]
    K -->|REVISE| V
    K -->|"PASS → enacted into laws/"| X
    D["Developer<br/>(never sees the plan)"] -->|implementation handoff| X["Tester<br/>results/T.md"]
    X --> V2["Verifier<br/>reviews results"]
    V2 -->|"fail: fail/T-rN.md"| D
    V2 -->|pass| MG["Merge"]
```

Each role runs in its own session (a new tab) and communicates only through designated files. The conductor just relays and sequences; it never makes the call on anyone's behalf.

## Requirements

| Requirement | Notes |
|---|---|
| [Claude Code](https://claude.com/claude-code) | One logged-in account is enough |
| [herdr](https://herdr.dev) | Terminal agent multiplexer (Apache-2.0). `install.sh` installs it via Homebrew if missing |
| git | Tasks are isolated with worktrees |
| Python 3 | Helpers for the account pool and folder-trust registration. Falls back to `python` / `py` if `python3` is missing |
| bash | macOS stock bash 3.2, Linux bash 5, Git Bash (Git for Windows) on Windows |

Runs on macOS, Linux and Windows.

**Windows**
- Install and run everything from **Git Bash** (Claude Code uses Git Bash on Windows too). Run `./install.sh` from Git Bash as well.
- Install herdr (PowerShell): `powershell -ExecutionPolicy Bypass -c "irm https://herdr.dev/install.ps1 | iex"`
- herdr tabs default to PowerShell. The runner detects the tab's shell and launches workers with PowerShell syntax, so there is nothing to configure (cmd.exe tabs are not supported).
- Start the herdr server with `orch.sh server`, so it keeps running after the Claude shell or SSH session exits.
- On Windows, the account pool reads usage only through the usage API and does not count running workers per account.

## Installation

### As a Claude Code plugin (recommended)

In Claude Code:

```
/plugin marketplace add kjy7097/herdr-orchestrate-kit
/plugin install herdr-orchestrate-kit@herdr-orchestrate-kit
```

From a terminal, the same thing is `claude plugin install herdr-orchestrate-kit --marketplace kjy7097/herdr-orchestrate-kit` (one line; it adds the marketplace first). Restart Claude Code (or run `/reload-plugins`) to load it. You get:
- the skills `herdr-orchestrate-kit:herdr-orchestrate` and `herdr-orchestrate-kit:verify-law` (say "run this plan with herdr" as usual)
- the command `/herdr-orchestrate-kit:herdr-config`. It is the `/herdr-config` described below; plugin commands only work with the plugin prefix, so type `/herdr-orchestrate-kit:herdr-config` wherever this README says `/herdr-config`

The plugin only installs those. Do the rest once yourself:
1. Install herdr if you don't have it: `brew install herdr`, or `curl -fsSL https://herdr.dev/install.sh | sh` (Windows: see [Requirements](#requirements)). The conductor checks for it with `orch.sh doctor` and tells you if it is missing.
2. Accept the permission warning once (see **One-time setup** below).
3. Review and verify-law start on the defaults (review every task; verify-law on coding tasks of difficulty 3 and up). Change them any time with `/herdr-orchestrate-kit:herdr-config` (see [Turning review and verification on or off](#turning-review-and-verification-on-or-off)). Your settings live in `~/.config/herdr-orchestrate/config.sh` and survive plugin updates.

Updating: marketplaces other than the official ones don't auto-update unless you turn it on under **Marketplaces** in `/plugin`. To update by hand: `claude plugin marketplace update herdr-orchestrate-kit`, then `claude plugin update herdr-orchestrate-kit@herdr-orchestrate-kit`, and restart Claude Code. The plugin lives in `~/.claude/plugins/cache/herdr-orchestrate-kit/herdr-orchestrate-kit/<version>/`, so the folder changes with each version. Projects keep working after an update, because the project shim (`.orch/bin/orch.sh`) looks up the current version each time it runs.

**Use one install method, not both.** If the `./install.sh` copy is also in `~/.claude/skills/`, Claude Code loads both skills (`herdr-orchestrate` and `herdr-orchestrate-kit:herdr-orchestrate`). To switch to the plugin, run `./uninstall.sh` first. While both are installed, project shims use the `~/.claude/skills` copy.

### Manual install (install.sh)

```bash
gh repo clone kjy7097/herdr-orchestrate-kit && cd herdr-orchestrate-kit && ./install.sh
```

What `install.sh` does (safe to re-run):
1. Runs `brew install herdr` if `herdr` is missing. Without Homebrew, it points you to the official install options:
   - `curl -fsSL https://herdr.dev/install.sh | sh` (installs to `~/.local/bin/herdr`; add `~/.local/bin` to your PATH)
   - `mise use -g herdr`, or a [release binary](https://github.com/herdrdev/herdr/releases)
2. Copies both skills into `~/.claude/skills/`. If a skill already exists with different contents, the old copy is moved to `~/.claude/skill-backups/<skill>.bak-<date>` (a backup inside the skills folder would be loaded as a duplicate skill).
3. Installs the `/herdr-config` slash command into `~/.claude/commands/`.
4. Sets execute permissions and checks the install with a syntax check and `orch.sh version`.
5. Creates the user config file `~/.config/herdr-orchestrate/config.sh` (only if it doesn't exist), which survives reinstalls.
6. Asks whether to enable the reviewer and verify-law (see [Turning review and verification on or off](#turning-review-and-verification-on-or-off)).

To install herdr yourself, run `./install.sh --no-herdr`.

**One-time setup**: workers have to run unattended, so they start with `--dangerously-skip-permissions`. Run `claude --dangerously-skip-permissions` once in a terminal and accept the warning. Workers are instructed to stay inside their own git worktree, but be aware that they execute commands without asking for permission.

## Usage

Open your project in Claude Code, make a plan, then:

```
> run this plan with herdr
```

What the conductor does (the skill walks it through):

```bash
S=~/.claude/skills/herdr-orchestrate   # skill folder: this path with ./install.sh; with the plugin it's the
                                       # "Base directory for this skill" Claude Code shows when the skill loads
bash $S/bin/orch.sh init . myproj   # .orch/config.sh, .orch/bin/orch.sh (shim), WORKER.md

O=.orch/bin/orch.sh
$O server                   # dedicated herdr session server for this project
wt=$($O wt T1)              # worktree + branch task/T1
p=$($O pane "$wt" T1)       # new tab
$O worker auto w-t1 "$p" T1 # launch per the brief's "배분: code:4" (allocation) line
$O watch T1 "$p" w-t1       # wait for the handoff commit (auto-failover on limits)
$O review-claude T1 "$p2" "$wt"
$O merge T1
```

Follow along from another terminal with `herdr session attach myproj`. To see which model an allocation resolves to, run `orch.sh which code:4`.

## Model allocation and how to change it

| Category | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| `code` | Opus medium | Opus high | Opus xhigh | Opus xhigh |
| `doc` | Sonnet high | Opus medium | Sonnet xhigh | Opus xhigh |
| `ppt` | Sonnet medium | Sonnet high | Sonnet xhigh | Opus xhigh |
| `research` | Sonnet high | Opus medium | Opus high | Opus xhigh |
| `review` | Opus xhigh | | | |
| `sec` (security only) | Opus medium | Opus high | Opus xhigh | Mythos high |

Default model IDs: Opus `claude-opus-5-6`, Sonnet `claude-sonnet-5-6`, Mythos `claude-mythos-5-2`. Fable (`claude-fable-5-2`) is not in the default table; it runs only if you assign it to a cell. (The intro video was recorded with the earlier table, where `code:4` and `review` ran on Fable.)

If you don't have access to a model, override it in `~/.config/herdr-orchestrate/config.sh` (see the skill folder's `config.sh` for every option):

```bash
MODEL_OPUS=claude-opus-5-5       # if you can't access Opus 5.6
ALLOC_code_4="fable high"        # change a single cell (ALLOC_<category>_<difficulty>, ALLOC_review)
ORCH_CODE_MODE=0                 # for environments without the experimental code mode
```

Settings are read in this order, later ones winning: `skill config.sh → ~/.config/herdr-orchestrate/config.sh → project .orch/config.sh → environment variables`.

**Mythos** is a security-only model available to approved organizations and accounts, so it is off by default (`ORCH_MYTHOS=0`, in which case `sec:4` runs on Opus xhigh). If you have an approved account, set `ORCH_MYTHOS=1`; with the account pool, list the allowed accounts in `ORCH_MYTHOS_EMAILS` or `ORCH_MYTHOS_ACCOUNTS`.

## Turning review and verification on or off

**Choose at install time.** Running `./install.sh` in a terminal first asks for the output language, then two questions about review (Enter accepts the default; on reinstall, the current value is kept):

```
Output language / 출력 언어 — installer, task board, stage names, orch.sh messages
  1) 한국어 (ko)   2) English (en)   3) auto — follow the locale / 로캘에 따라
Reviewer — have a separate Opus xhigh reviewer check each task a worker finishes?
  1) Review every task (recommended)   2) Only tasks at difficulty 3+   3) No review
verify-law — run a separate verifier, critic and tester on coding tasks? (sessions per task: 2 → 4–5)
  1) Coding difficulty 3+ (recommended)   2) Coding difficulty 4 only   3) Off
```

The language default is decided from your locale (`LC_ALL`, `LC_MESSAGES`, `LANG`: Korean if it starts with `ko`, otherwise English). If you are upgrading from an earlier version (a settings file without `ORCH_LANG`), the installer doesn't ask and keeps Korean output (`ORCH_LANG=ko`); switch with `/herdr-config lang en`.

To skip the questions, pass flags: `./install.sh --lang=en --review=off --verify=4` (`--lang`: `ko` | `en` | `auto`; `--review`/`--verify`: `on` | `off` | `1`–`4` = that difficulty and above). Use `--yes` to accept the defaults.

verify-law applies **only to coding tasks (`code`, `sec`)**. Doc, slide and research tasks get the reviewer only.

**After install, change it right from Claude Code.**

```
/herdr-config                     show current settings
/herdr-config review off          turn the reviewer off
/herdr-config review 3            review only tasks at difficulty 3+
/herdr-config verify off          turn verify-law off
/herdr-config verify 4 --project  verify-law for coding difficulty 4, this project only
/herdr-config lang en             English output (lang ko: Korean, lang auto: follow the locale)
```

You can also just say "turn off review" or "skip verification for this project", and the conductor runs the same command. From a terminal: `bash $S/bin/orch.sh config review off` (`$S` is the skill folder, see [Usage](#usage)). To see how the policy applies to a task, run `orch.sh policy T1`; to review a single task while review is off, use `ORCH_REVIEW_FORCE=1 orch.sh review-claude …`.

## Task board

When orchestration starts, the conductor first asks: **"Do you want a task board too?"**
- If yes, it creates one with `orch.sh board init`. If no, it records `orch.sh board off` and won't ask again for that project.
- The board is a single static HTML page (`.orch/board/index.html`) that reads well on a phone.
- It shows:
  - Done / in-progress / waiting counts and a progress bar
  - A kanban (waiting → developing & fixing → testing & review → merged)
  - Stage, allocation, model and account for each active task
  - Recently merged tasks and the `.orch/BACKLOG.md` queue
  - Per-account usage, if you use the account pool
- Stages are distinguished by shape (● ◆ ■ ○ ✓) and text, not just color.
- **Every active task gets a status**, so you can tell at a glance whether it is stuck, finished, or waiting on something else:
  - ▶ **Working**: one of the task's worker tabs is busy (herdr `working`). The worker's current activity is shown in one line.
  - ✓ **Done**: the worker is idle and a handoff or result file (`.orch/handoff/`, `.orch/verify/results/`, `.orch/review/`) was committed after the stage was last set. It's waiting for the conductor to pick it up. This doesn't rely on a "DONE" commit title.
  - ⏸ **Waiting**: the stage is `waiting — <reason>` (or `대기 — <reason>`), the BACKLOG line says it runs after another task (`after T3` or `T3 뒤`), or a verify-law role of the same task (such as the tester) is working. Task IDs mentioned in the reason are shown.
  - ⚠ **Possibly stuck**: the worker is idle with no handoff, is stuck on a permission prompt, has shown the same screen for 15 minutes while "working" (`BOARD_FROZEN_MIN`), or there is no tab and no handoff.
  - Each task also shows a stage bar (develop → tester → verify → merge), time spent in the current stage, and when it last committed.

**It updates itself.**
- Launching a worker marks the task "developing", launching a reviewer marks it "verifier review", merging marks it "merged", and the board is regenerated each time.
- Other stages (fixing, tester check, waiting with a reason) are recorded by the conductor, e.g. `orch.sh stage T1 fixing`. A stage starts with one of: `developing`, `fixing`, `tester check`, `verifier review`, `waiting — <reason>` (or `waiting: <reason>`), `merged`. The Korean names work too and can be mixed with English ones: `개발 중`, `수정 중`, `테스터 확인`, `검증자 검토`, `대기 — <까닭>`, `합침`. The stages recorded automatically follow your output language (`ORCH_LANG`). Write the reason with waiting stages (e.g. `waiting — after T3 merges`) so the board can show what the task is waiting for.
- On macOS (launchd) and Linux (crontab) the board is rebuilt every 2 minutes, and the page auto-refreshes every 2 minutes. On Windows it is rebuilt only when a stage changes.
- If the page you are looking at is old (10 minutes by default), it says so: "⚠ Old snapshot — generated 47 min ago". A phone that goes offline with the page open keeps the last page and shows this warning instead of a browser error.

```bash
.orch/bin/orch.sh board            # current state (on / off / undecided)
.orch/bin/orch.sh board init       # enable, build, schedule refresh, print the URL
.orch/bin/orch.sh board share on   # also build the shareable page (see below)
.orch/bin/orch.sh board off        # disable and unschedule (won't ask again)
.orch/bin/orch.sh stage T1 "tester check" "opus xhigh"   # or "테스터 확인"
```

**Sharing it (optional).** The full board contains task titles, backlog text, worker activity, and model and account usage. To show progress to someone else, use the separate shareable page. It has only task IDs, a fixed stage name, the status, counts and the time it was generated.
- `orch.sh board share on` builds it in its own folder, `.orch/board-share/`, so serving that folder never exposes the full board. With a web server set up (below), it is linked as `<session-name>-share`.
- `orch.sh board share only` does the same but removes the web link to the full board, which then stays a local file.
- `orch.sh board share off` deletes the page and its link.
- Task IDs are shown as they are, so don't put anything private in them. The page has no login: whoever can open the URL can see it.

**Serving it on the web (optional).**
- If you already run a web server, set two values in `~/.config/herdr-orchestrate/config.sh`:
  - `BOARD_LINK_DIR=<directory that server serves>`
  - `BOARD_URL=<server URL>`
- `board init` then links `<session-name>` inside that directory and reports the board URL as `<BOARD_URL>/<session-name>/`.
- Without a server, just open the board file in a browser. For a quick preview: `python3 -m http.server -d .orch/board 8080`.

## Optional: several accounts (account pool)

With a single account there is nothing to set up: workers run on the default `~/.claude` account. When a 5-hour or weekly limit is hit, workers wait for the reset. (Tasks you assigned to Fable continue on Opus xhigh when only the Fable limit is hit.)

If you legitimately use more than one Claude account on the same machine (say, a personal account and a work or team seat), the runner can choose, for each worker, an account that still has room, and it can keep a project on one account. Use only accounts you're entitled to use, and follow each account's terms (for example, keep work projects on the work account with `ORCH_ACCOUNT`).

```bash
mkdir -p ~/.claude-accounts/work
CLAUDE_CONFIG_DIR=~/.claude-accounts/work claude     # then /login inside
bash $S/bin/orch.sh usage refresh                     # $S = skill folder (see Usage)
```

The pool switches on automatically as soon as at least one logged-in account exists under `~/.claude-accounts/` (`ORCH_POOL=auto`). Once on:
- For each worker, it reads every account's 5-hour, weekly and Fable usage (same source as `/usage`, cached for 10 minutes) and, among accounts under the caps (5-hour 90%, weekly 95%, Fable 95%), **uses the one whose weekly limit resets soonest**.
- If you assign tasks to Fable, `ORCH_FABLE_RESERVE=70` holds back part of the weekly budget for them on accounts with Fable quota left (off by default).
- When an account hits a limit, it is benched until its reset time and the worker resumes on another account.
- `ORCH_ACCOUNT=<name>` in a project config pins that project to one account; workers and reviewers then run only there and never move to another account (a Fable limit falls back to Opus on the same account; other limits wait for the reset). `ORCH_POOL=0` turns the pool off. Change the accounts folder with `ORCH_ACCOUNTS_DIR`.
- Status line (optional): `python3 $S/bin/install_statusline.py` registers a usage status line in every account's settings (existing values are backed up).

## Uninstall

Plugin: in Claude Code open `/plugin` and remove it from the **Installed** tab, or from a terminal:

```bash
claude plugin uninstall herdr-orchestrate-kit@herdr-orchestrate-kit
claude plugin marketplace remove herdr-orchestrate-kit     # optional: also forget the marketplace
```

Before that, run `.orch/bin/orch.sh board off` in each project that uses the task board, so its periodic refresh is unscheduled. The plugin leaves your settings and account-pool state; to remove them too: `rm -rf ~/.config/herdr-orchestrate ~/.claude/orch-state ~/.claude/orch-probe`.

Manual install:

```bash
./uninstall.sh            # move both skills and /herdr-config to ~/.claude/skill-backups/, unschedule board refresh
./uninstall.sh --purge    # + user config (~/.config/herdr-orchestrate) and account-pool state (~/.claude/orch-state)
```

herdr itself is left installed (`brew uninstall herdr`, or delete `~/.local/bin/herdr`). Your projects' `.orch/` folders are left untouched.

## Files

```
.claude-plugin/
  plugin.json                 Claude Code plugin manifest
  marketplace.json            single-plugin marketplace (/plugin marketplace add kjy7097/herdr-orchestrate-kit)
install.sh / uninstall.sh     manual install into ~/.claude/skills and ~/.claude/commands / uninstall
docs/video/                   intro video (mp4) and key frames
video/                        intro video source (HyperFrames project)
commands/herdr-config.md      /herdr-config slash command (review, verify-law, output language)
skills/herdr-orchestrate/
  SKILL.md                    conductor playbook
  config.sh                   defaults: model IDs, allocation table, optional features
  bin/orch.sh                 shared runner
  bin/taskboard.py            task board generator (optional)
  bin/pool.py                 account pool (optional)
  bin/usage_api.py            per-account usage reader (API)
  bin/usage_probe.py          per-account usage reader (/usage screen, fallback when the API fails)
  bin/statusline.py           status line (optional)
  bin/install_statusline.py   status line installer (optional)
  templates/                  project .orch/ scaffold (config.sh, shim, WORKER.md / WORKER.en.md, folder-trust registration)
skills/verify-law/
  SKILL.md                    verify-law playbook
  templates/                  .orch/verify/README.md and per-role brief templates
```

## License

[MIT](LICENSE)
