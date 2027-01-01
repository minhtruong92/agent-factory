# Agent pipeline (BA → Dev → Review → QA on GitHub issues)

One agent CLI (Claude Code, or GitHub Copilot CLI with `AGENT_CLI=copilot`) plays three roles. The runner (`scripts/agents/run.sh`) is the only thing that talks to GitHub;
the agents only read prepared files, change code and write reports. You stay in control of two gates: **approving requirements** and
**merging pull requests**. Everything in between is automated by `scripts/agents/run.sh`.
The second gate depends on the size of the issue: small ones (1 to 3 story points) are merged by the script
when QA passes and CI is green; bigger ones (4 and up) always wait for you. See "Story points and merging".

```
 you + BA agent          run.sh (dev agent)            run.sh (QA agent)            you
┌────────────────┐      ┌──────────────────┐         ┌──────────────────┐      ┌─────────────┐
│ requirement ───┼─ok──▶│ ready → in-progress → in-review ──▶ qa-passed ├─────▶│ review+merge│
└────────────────┘      └──────────────────┘    │    └──────────────────┘      └─────────────┘
                                 ▲              │ FAIL
                                 └── needs-fix ◀┘            any role stuck / out of attempts ──▶ needs-human
```

| Label | Meaning | Who sets it |
|---|---|---|
| `need-ba` | A raw idea or request: the BA agent explores it and plans it into issues | you |
| `need-qc` | QC has to look first: a suspected bug, a customer's workaround, "please check this" | you |
| `epic` | An idea that was split; closed when its parts are done | `run.sh` |
| `autopilot` | Explore-and-build: see below | you, or `/af:ba explore-and-build` |
| `requirement` | Draft agreed with the BA agent, waiting for your approval | BA agent |
| `ready` | Approved, dev agent may start | you (or the BA agent when you explicitly approve an issue) |
| `in-progress` | Dev agent running | `run.sh` |
| `code-review` | PR open, the reviewer agent reads the code (`REVIEW_STEP=1`) | `run.sh` |
| `in-review` | PR open, QA agent will review | `run.sh` |
| `needs-fix` | Code review or QA failed, dev agent addresses the review | `run.sh` |
| `qa-passed` | QA verdict PASS: your turn to review and merge | `run.sh` |
| `needs-human` | Blocked, ambiguous, or out of attempts. Agents ignore the issue until you act | `run.sh` |
| `points-1` … `points-7` | Story point estimate (see below). Exactly one per issue | BA agent (or you) |

Agents never touch the state labels, never merge, never approve.

The GitHub **Status** of the issue follows the labels (the script sets it whenever it changes a label):
`requirement` → Backlog, `ready` → Todo, `in-progress` / `needs-fix` → In progress, `in-review` / `qa-passed` →
In review, merged → Done (the issue is closed as completed). `needs-human` leaves the status as it was. Only `run.sh` merges, and only as described
under "Story points and merging". They end each run with one line: `RESULT: ...`.
No RESULT line = a failed run, counted against `MAX_ATTEMPTS`.

## Start with QC (`need-qc`)
```
need-qc → QC on the base branch ─┬─ confirmed ─────────▶ ready (then dev, review, QA as usual)
                                 ├─ several problems ──▶ need-ba
                                 └─ not reproduced / unclear ──▶ needs-human
```
Put `need-qc` on an issue when someone has to find out what is true before anyone develops: a bug a user describes, a
workaround a customer uses, a complaint. The role `agents/qc-triage.md` uses the app of `BASE_BRANCH` (with
`QA_MODE=blackbox` it gets `qa-env/` of the base branch and no source code; without `qa-env/` there the issue goes to
`needs-human`). It writes steps to reproduce, severity, acceptance criteria and test cases; the runner posts that as a
comment on the issue, where the developer and QA read it, and publishes the screenshots. Nothing is pushed. Do not add
`ready` yourself. Without a `points-N` label the pull request waits for your merge; add one (1 to 3) before or after
the investigation to let it be merged automatically.

## Start with the BA (`need-ba`)
```
need-ba → BA plans ──▶ issues labelled ready + points-N ──▶ dev, review, QA ──▶ the idea (epic) is closed
```
Put `need-ba` on an issue that holds a raw idea. The role `agents/ba-plan.md` explores it without asking you anything,
writes down what it assumed, and plans issues of 3 points or less. The runner checks the whole plan, creates the issues
in order (with `Depends on #N`), posts the plan on the idea and labels it `epic`. **The new issues are `ready` at
once**: adding `need-ba` is your approval. To approve each requirement yourself, use `/af:ba` (the interview) instead.
At most `BA_MAX_ISSUES` (20) issues per idea; a plan that is wrong anywhere creates nothing. The BA stops with
`needs-human` when a wrong guess would be costly (money, personal data, existing data, a paid service).

The loop takes work in this order: `needs-fix`, `in-review`, `code-review`, `need-qc`, `ready`, `need-ba`.

## Explore and build (`autopilot`)
`/af:ba explore-and-build <idea>` (or `#N`) creates the idea issue with `need-ba` and `autopilot` and runs the loop
until nothing is left. The BA passes `autopilot` on to every issue it creates. For an issue with that label, and only
with `REVIEW_STEP=1`, two things that would otherwise wait for you are merged:

- a change of `qa-env/` (the first issues of a new project have to write it; the reviewer reads it);
- a pull request in a repository where **nothing reports CI** (no workflow, no check run, no commit status). Then only
  `checks.sh` (if the project has one), the reviewer and QA stand between the code and `BASE_BRANCH`. Add CI as soon
  as you can. "Nothing reports CI" means: no workflow, and no check run or commit status on the commit, the base branch
  or the last commits of the pull request for `NO_CI_WAIT` (180) seconds. CI that only ever reports on some branches
  and starts later than that is not seen: set `NO_CI_WAIT` higher, or do not use autopilot there. The token has to
  read check runs and commit statuses. A fine-grained token cannot read check runs, so with it (the one the GitHub
  Actions workflow asks for) this exception never applies on a private repository; `doctor` says so.

Everything else stays: red or unfinished CI, protected paths (`AUTO_MERGE_DENY`; in the Node preset this includes
`package-lock.json`, so a new dependency waits for you), issues over `AUTO_MERGE_MAX_POINTS`, `AUTO_MERGE=0`,
`needs-human`. Whatever depends on a waiting pull request waits too; run again after you merged it.

## Story points and merging
The BA agent estimates every issue when it drafts it, you confirm or change the number, and it goes on the issue
as a `points-N` label (and an `### Estimate` section in the body).

| Points | Time to a merged, tested PR | After QA passes |
|---|---|---|
| 1 | about 1 hour | merged by `run.sh` if CI is green |
| 2 | about 4 hours | same |
| 3 | about 1 day | same |
| 4 | about 2 days | `qa-passed`: you approve and merge |
| 5 | about 3 days | same |
| 6 | about 1 week | same |
| 7 | more than 1 week | must be split. The BA does not create it; if one exists, the dev agent does not start (`needs-human`) |

For points 1 to 3, `run.sh` squash-merges the PR itself only when **all** of these hold, otherwise it leaves
`qa-passed` with the reason in a comment (it never merges blindly):
- QA verdict is `PASS` and the issue has a `points-N` label with N ≤ 3 (no label counts as "big").
- CI is green on the exact head commit (all check runs completed, none failed). If the token cannot read checks,
  that counts as "unknown", not as green. The merge uses `--match-head-commit`, so nothing pushed after the
  check can slip in.
- The PR is not a draft, comes from this repository and targets `BASE_BRANCH`.
- (`autopilot` issues have two exceptions, see "Explore and build".)
- It changes none of the protected paths (`AUTO_MERGE_DENY` in `.agents/config`: `.github/`, `.claude/`, `.agents/`, any `AGENTS.md` or `CLAUDE.md`,
  `scripts/agents/`, `deploy/`, `Dockerfile`, plus `Makefile` or `package-lock.json` in some presets), so the pipeline cannot rewrite its own rules or
  deploy config.
After merging, the script closes the issue itself (`Closes #N` only works when the PR targets the repository's
default branch). Switch the behaviour off with `AUTO_MERGE=0`; change the threshold with `AUTO_MERGE_MAX_POINTS`.

## Code review before QA (`REVIEW_STEP=1`)
```
ready → in-progress → code-review → in-review → qa-passed
                           │ FAIL
                           └──▶ needs-fix
```
The dev agent's pull request gets the label `code-review`. The runner test-merges it with `BASE_BRANCH` in a throwaway
worktree and starts the role `agents/reviewer.md`: acceptance criteria and root cause before the diff, the project's
checks, every reader and writer of what changed, and a mutation test of the new tests. Only a `PASS` moves the issue to
`in-review`, where QA picks it up. A `FAIL` goes back to the developer. A pull request that conflicts with the
base branch goes back to the developer too: the runner starts the merge in the developer's worktree, the developer
resolves it, and the result is reviewed and tested again. Reviews that fail or give no verdict are capped by
`MAX_ATTEMPTS`; a review that passes is not counted. Nothing from the review worktree is pushed.

A QA pass counts for one commit. `run.sh` merges only that commit, and a `qa-passed` pull request that gets new
commits or starts to conflict goes back to be checked. `run.sh` cannot stop a person from merging by hand.

`init` turns it on. A project set up earlier keeps the old flow until it adds `REVIEW_STEP=1` to `.agents/config` and
runs `run.sh labels` again.

## Checks before a push (`.agents/checks.sh`)
When the dev agent says DONE, the runner does not take its word for it. Before anything is pushed:

1. **The rules may not be loosened.** A branch that changes a file matching `CHECK_RULES` (lint and test
   configuration), or adds more lines matching `CHECK_SILENCERS` (`eslint-disable`, `.skip`, `//nolint`) than it
   removes, is not pushed. For an issue that is about the rules, run it with the setting empty (`CHECK_RULES= run.sh once`).
2. **`.agents/checks.sh` must exit 0.** The script comes from the runner's checkout, and runs on the committed work in
   a clean checkout, with `CI=true`, without the GitHub and model tokens, at most `CHECKS_TIMEOUT` (default 20m).

When either fails, the issue goes back to the queue and the run counts as an attempt. The commits stay in this clone
(`refs/agent-pipeline/unpushed/issue-N`) with the output in `.agent-state/checks/issue-N.log`, and the next dev run
gets both and fixes them. `run.sh reset N` throws them away.

Know this before you rely on it:
- The machine needs what the checks need (a database for integration tests, the right language version). A check that
  cannot pass here uses up the attempts of every issue: run `bash .agents/checks.sh` on the base branch first.
- A clean checkout has no ignored files such as `.env`. The script has to create the settings the tests need.
- The script runs code of the branch on your machine. That is not a sandbox.
- Files the scripts of the branch control (such as `package.json`) can still be weakened: call the tools directly in
  `checks.sh`, and the reviewer agent has to catch the rest.
- Test files that the QA agent adds are not checked this way; CI is what covers them.
- A project set up earlier has no `checks.sh`, so nothing changes until you add it (`doctor` warns).

The reviewer stage (`REVIEW_STEP=1`) runs the same script on the change merged with the base branch. A failure there
fails the review whatever the reviewer says. The developer cannot merge the base branch, so a failure that only shows
after merging ends in `needs-human` once the attempts are used up.

### The checklist, and projects that have af already
`templates/checklist.md` says what every project has to check (code, tests, coverage, dependencies, secrets,
security) without naming a tool. `/af:checks` has the AI set the project up against it, prove each check by breaking
it on purpose, record the result in `.agents/checklist.md` and open a pull request. `init` offers it for a new
project. For a project set up earlier, update the plugin, then `run.sh doctor` says whether the checks are missing or
behind the checklist; `doctor` changes nothing, run `/af:checks` to upgrade.

## Black-box QA (`QA_MODE=blackbox`)
QA works like a tester outside the team: it gets the issue and the running app, never the source code. No extra agent
run: the QA job uses the role `agents/qc.md` instead of `agents/qa.md`.

1. **The developer builds the environment** and commits it on the branch. It is reused by later issues.

   | File | What it does |
   |---|---|
   | `qa-env/up.sh` | Run from the repository root. Builds and starts the app on mock data, returns when it is ready, leaves services in the background with their output in a file. Safe to run again. A program without a server is copied into `$QA_WORK_DIR`. |
   | `qa-env/down.sh` | Stops it (optional). |
   | `qa-env/README.md` | How to use the app: URL or command, test accounts, test data. The only thing QA is told about it. |

2. **The runner starts it** from its own checkout of the branch, without its GitHub and model tokens, at most
   `QA_ENV_TIMEOUT` (default 10m), and stops it after the verdict. If a file is missing or `up.sh` fails, the issue
   goes back to the developer (`needs-fix`) and no QA agent is started.
3. **QA works in a new folder outside the repository** (under `$TMPDIR`) that holds `issue.md` and `ENV.md`. It gets no
   PR text, no git, and of the commands only `QA_COMMANDS`.

A pull request that changes `qa-env/` is never merged automatically: it decides what QA tested.

What you give up: **nobody reads the code**. QA cannot see weakened tests, unrequested changes or security problems
that do not show in the app, and it adds no tests. CI, the protected paths and your own review are what is left.

How strong the separation is:
- `run.sh` with `claude`: reading the clone with the file tools or `cat` is denied. It is **not a sandbox**: an
  interpreter or `curl file://` in `QA_COMMANDS` can still read any file of the machine.
- `run.sh` with `copilot`: Copilot's own limit to the working folder, with the same gap.
- `/af:run`: the sub-agent has the session's tools, so this is an instruction only.
- For a hard boundary, have `up.sh` run the app somewhere QA can only reach over the network, and run the pipeline so
  that the QA process cannot read the clone (another user or container). The runner does not set that up.

## What is project-specific, and where it lives
| File | Holds | Read by |
|---|---|---|
| `.agents/config` | Branch name, which commands agents may run (`AGENT_COMMANDS`, `QA_COMMANDS`), protected paths (`AUTO_MERGE_DENY`), which files QA may add (`TEST_FILE_REGEX`), limits, `QA_MODE`. Plain `KEY=value` lines: it is parsed, never executed, unknown keys are refused, and an environment variable of the same name wins | the runner |
| `.agents/checks.sh` | Build, lint and test commands that must pass before a push | the runner |
| `.agents/project.md` | What the project is, how to run the checks, the PR template, how to take screenshots | put into every agent prompt |
| `.agents/code-notes.md` (optional) | Traps in the code that the reviewer or QA reported and you want remembered | put into the dev, reviewer and code QA prompts, never into black-box QA |
| the plugin's `agents/{dev,qa,ba}.md` | The roles. Nothing in them names a language, a framework or a branch. They live in the plugin, outside the project repository | the runner copies the role into each worktree; the BA is `claude --agent af:ba` |

The runner reads all of these from **its own checkout, never from a pull request branch**, so a PR cannot rewrite
the rules, the commands or the instructions of the agent that reviews it. They are also in `AUTO_MERGE_DENY`, so
changing them always needs a human.

To use the pipeline in another project: install the plugin and run `/af:init` (or the plugin's
`scripts/init.sh`) there; it writes `.agents/`, the GitHub templates and the launcher `scripts/agents/run.sh`, and you
complete `.agents/project.md`. Nothing else is project-specific.

## One-time setup
```bash
gh auth login                       # the account that owns/can push to the repo
scripts/agents/run.sh labels        # creates the labels above (state labels and points-1..7); safe to repeat
scripts/agents/run.sh selftest      # proves, with the real agent CLI, what an agent can and cannot do on this machine
# optional, in a checkout of agent-factory: plugins/af/test/run-tests.sh  (the pipeline's own tests, no network)
```
Needs `claude` or `copilot` (logged in with your subscription), `gh`, `git`, `jq`. How to use Copilot is in the
[README](../README.md#claude-code-or-github-copilot-cli). On macOS also `brew install coreutils`
for `gtimeout` (per-run time limit).

## Daily use
1. **Requirements (interactive).** `claude --agent af:ba`, describe what you want. The BA asks questions, drafts small issues
   as a user story with plain-language acceptance criteria (no code details), creates them as `requirement` after you confirm. Say "approved #12" and it
   moves that issue to `ready`. (Or just add the `ready` label yourself.)
2. **Let it run.** `scripts/agents/run.sh` handles, in this order: `needs-fix` (dev), `in-review` (QA), `code-review` (reviewer), `ready` (dev),
   one item at a time, until nothing is left, `MAX_ACTIONS` is reached, or the usage limit of the agent CLI is hit
   (exit code 75; run again after it resets).
3. **Review.** Issues in `qa-passed` have a PR with a QA review comment (criterion → evidence table) and the QA
   screenshots on the issue. You read and merge. Small PRs (1 to 3 points) that passed QA and CI were already merged
   by `run.sh`: the issue is closed and a comment says so, so check those after the fact.
   `Closes #N` closes the issue. Look at `needs-human` issues for the reason in the comments.

Whoever merges, the issue ends up closed: at the start of every run (and with `run.sh sync`) the script closes
issues whose pull request was merged, removes their pipeline labels and sets the status to Done. A PR that was
closed *without* merging sends its issue to `needs-human`.

Other commands: `run.sh doctor` (checks everything a run needs, changes nothing), `run.sh once` (one item), `run.sh status` (queue by label), `run.sh sync` (close merged issues, align statuses),
`run.sh reset N` (clear attempt counters after you fixed a `needs-human` issue),
`DRY_RUN=1 run.sh` (read-only: shows what would happen).

## Running it inside a session (`/af:run`)
The session coordinates and its sub-agents do the work; the runner still decides everything about GitHub. Each job is
two calls:

1. `run.sh next` picks the issue, counts the attempt, prepares the worktree and the prompt, and prints `ACTION=dev|qa`,
   `ISSUE`, `DIR`, `ROLE_FILE` and `PROMPT_FILE`. It prints `ACTION=idle` when nothing waits, and `ACTION=busy` when
   another session holds an issue (`in-progress` and changed in the last `STALE_AFTER` seconds, default 7200; an older
   one is put back into the queue). An unfinished job is handed out again.
2. `run.sh finish N` takes the sub-agent's `RESULT:` line (argument or stdin) and does what the loop does after an agent
   run. `run.sh abort N` gives a job back, uncounted, when no sub-agent could be started.

`run.sh doctor session` checks what this way needs (no agent CLI). The sub-agents have the session's own tools and
permissions, so "no `gh`, no push" is an instruction here, not an allowlist. The runner refuses to publish when the
branch or its pull request changed while the agent worked. That catches mistakes, not a hostile agent: for that, use the
terminal loop.

If a push is refused, the runner tries to push a throw-away `agent/push-probe-*` branch. When that is refused too (a
cloud platform or token that does not allow `agent/*`), it does not count the attempt and stops with exit code 4.

## Before every run: `run.sh doctor`
`loop` and `once` run the same checks silently first and refuse to start (exit code 2) when one fails; `doctor` prints
all of them. FAIL means fix it first, WARN means it works but you should know.
- tools: `git`, `gh`, `jq` and `claude` or `copilot` installed; `timeout`/`gtimeout` (WARN only)
- `gh` is logged in and can read the repository; the pipeline labels exist (`run.sh labels`); the token can read
  workflow runs (WARN: without it nothing is merged automatically)
- **this checkout is on `BASE_BRANCH` and not behind `origin/BASE_BRANCH`**: the roles and `.agents/` are taken from this
  checkout, so running from a feature branch or an old clone means running old rules. `ALLOW_ANY_BRANCH=1` overrides it
  for a rehearsal.
- WARN: unpushed commits, uncommitted edits in the pipeline's files, default branch different from `BASE_BRANCH`
  (then `Closes #N` does not close issues), no Chrome (QA cannot screenshot), issues left `in-progress` by a crash.

## First real run, step by step
1. The pipeline changes must be on the base branch: merge the pull request that contains them, then on the machine
   that will run it: `git switch main && git pull`. Never run it from a feature branch.
2. Tools: `gh`, `jq`, `claude` or `copilot` (logged in: run it once by hand), and on macOS `brew install gh jq coreutils`.
3. `gh auth login` with the account that owns the repository (token: Contents, Issues, Pull requests write, Actions read).
4. `scripts/agents/run.sh labels`, then `scripts/agents/run.sh doctor` until no FAIL is left, then
   `scripts/agents/run.sh selftest` (a tiny real agent: it must be able to write and commit, and must not reach `gh` or
   `git push`; a WARN about writing outside its folders means this machine's permission settings are permissive).
5. `DRY_RUN=1 scripts/agents/run.sh once`: shows what it would do, changes nothing.
6. First live run with `AUTO_MERGE=0 scripts/agents/run.sh once` on one small, low-risk issue: nothing is merged by the
   script, you read the PR, the QA review and the screenshots yourself. Check the logs in `.agent-state/logs/`.
7. Only when that looks right, drop `AUTO_MERGE=0` and use `run.sh` (the loop).

## Who does what (the agents have no GitHub access)
| Step | Runner | Agent |
|---|---|---|
| Issue text | writes `issue.md` with the body and the comments of trusted authors only | reads it |
| Dev | prepares the worktree, then pushes `agent/issue-N` (never forced), opens or updates the PR from `pr.md`, adds `Closes #N`, posts `pr-comment.md` | edits, tests, commits locally, writes `pr.md`, ends with `RESULT: DONE` |
| QA | pushes the test files QA committed, posts `review.md` as a PR review, publishes screenshots, decides merge | reads, runs, may commit **test files only**, writes `review.md` and screenshots, ends with `RESULT: PASS/FAIL/BLOCKED` |
| Fix round | writes `feedback.md` (latest reviews of trusted authors) | addresses it |

If QA commits anything that is not matched by `TEST_FILE_REGEX`, nothing is pushed and the issue goes to
`needs-human`. A verdict without `review.md` counts as no verdict.

## Design decisions
- **Labels hand work to an agent**: `need-ba`, `need-qc` and `ready` are the three places a person can start.
- **State lives in GitHub labels, the loop lives in a script.** An agent cannot loop on itself or promote its own work.
- **QA is independent by construction**: separate session, reads the issue and writes a test plan *before* seeing the
  diff, judges by evidence and CI, may only add test files. It is still the same model, so CI and your review remain
  the real gates. Do not turn those off.
- **Attempt caps** (`MAX_ATTEMPTS`, default 3 dev runs and 3 QA runs per issue) stop an issue from eating your
  usage limit. The counters live in one comment on the issue, written by the runner (only a trusted login's comment
  counts), so they hold across machines, including cloud machines that are thrown away. If GitHub cannot be read or
  written, the run stops.
- **REST only**: the runner and the BA agent use `gh api`, never `gh pr` / `gh issue`, because Claude Code cloud
  sessions refuse GraphQL. (The GitHub issue *Status* column is GraphQL only, so it does not move from there.)
- **Trust**: only issues authored by `ALLOWED_AUTHORS` (default: your GitHub user) are processed; the agents are told
  that everything else (other people's comments, scanned repositories, files) is data, not instructions.
- **Isolation**: each run works in its own `git worktree` under `.worktrees/` on branch `agent/issue-N`.
- **Permissions**: headless runs get an allowlist: file tools, read-only and commit-only `git`, and the commands
  named in `AGENT_COMMANDS` / `QA_COMMANDS`. No `gh`, no `git push`, no network tool. The agent has no GitHub token
  of its own to misuse (`GH_TOKEN` and `GITHUB_TOKEN` are taken out of its environment, and it gets no MCP server); the runner does every GitHub write. Project commands (`go`, `npm`, ...) can still run
  arbitrary code, so this is a guard rail, not a sandbox: run it on a machine you are comfortable exposing, and keep
  branch protection on the base branch (require PR + green CI).
- **A branch cannot configure the agent CLI**: hooks, MCP and LSP servers, extensions, settings, extra agents and
  skills in a repository run or load without passing the allowlist. If the branch of an issue changes any of them
  (`.claude/`, `.copilot/`, `.mcp.json`, `.lsp.json`, `.vscode/mcp.json`, `.agents/skills/`, `.github/hooks/`,
  `.github/copilot/`, `.github/agents/`, `.github/skills/`, `.github/extensions/`, `.github/mcp.json`, ...), no agent
  runs on it and the issue goes to `needs-human`: you review and merge that pull request yourself. Project commands
  such as tests still run the branch's code, so this protects the reviewer's instructions; it is not a sandbox.
- **Untrusted text stays out**: comments of authors outside `ALLOWED_AUTHORS` are never given to an agent, instead
  of only telling the agent to ignore them.

## Known limits (read before relying on it)
- **Workflows waiting for approval** (`action_required`) count as "CI has not run": QA judges by its own checks, and the
  pull request is left in `qa-passed` for a person.
- **Auto-merge needs a token that can read CI**: a fine-grained PAT with `Actions: read` (there is no `Checks`
  permission for fine-grained tokens, so the script reads the workflow runs of the head commit), plus
  `Pull requests: write`, `Contents: write` and `Issues: write`. Without it every PR stays `qa-passed` for you.
  Branch protection on the base branch can still refuse the merge (for example "required approving review"):
  the script then leaves the PR to you. Keep protection on and let CI be a required check: the script's CI check is a second guard.
- **Default branch**: if the repository's default branch is not `BASE_BRANCH`, GitHub does not close issues from
  `Closes #N`. The script closes auto-merged issues itself; for human merges, close the issue or change the
  default branch.
- **Self-approval**: PRs are opened with your GitHub token, so GitHub does not let the same account *approve* them.
  QA leaves a review *comment* and the `qa-passed` label instead. For real approvals use a separate bot account or a
  GitHub App for the QA role.
- **Errors in a step are not fatal by design**: the steps run inside `pick_and_run || ...`, where bash ignores `set -e`.
  The code therefore checks the risky points itself (worktree creation, "is the worktree on `agent/issue-N`" before any
  push). Keep doing that when you add a step.
- **Usage**: every run draws from your subscription limits (5-hour and weekly windows). The script stops cleanly when
  it detects a limit message (pattern `LIMIT_RE`, one per CLI), but that detection is text-based: check it against a real limit
  message and adjust. Anthropic has changed how automated usage is billed before; re-check the current terms for
  `claude -p`, and keep this to your own repository and your own account.
- **Not tested against live model and GitHub writes.** `plugins/af/test/run-tests.sh` runs the state machine against
  a fake `gh` and a fake `claude` / `copilot` on a throw-away repository (happy path, auto-merge rules, QA fail → fix → pass,
  silent/blocked agents, usage limit, attempt cap, config handling, QA touching non-test files, ...). That proves the
  runner's logic, not that a real model follows the role files. Try it first on one small, low-risk issue and
  read the log (`.agent-state/logs/`).
- Sequential by design (one issue at a time) to keep usage and merge conflicts predictable. For the order of issues
  that depend on each other, see [Order of issues](#order-of-issues).
- A crash (power loss) can leave `in-progress` on an issue: remove it and add `ready` or `needs-fix` back.

## Order of issues
Write `Depends on #N` in an issue (`Blocked by #N` and `Merge after #N` work too, also as a list: `Depends on #3, #4`).
The runner then leaves that `ready` issue alone until `#N` is closed as done, or, when `#N` is a pull request, merged.
Everything else is taken oldest first, so you can approve all parts of a split at once.

- A dependency that needs a human merge holds back the issues after it until you merge it.
- A dependency closed as *not planned* or as a duplicate, or a pull request closed without a merge, sends the waiting
  issue to `needs-human`.
- `run.sh status` lists what is waiting for what. Issues that depend on each other in a circle wait for ever: remove
  one of the lines.
- Only new work is held back. A fix, review or QA run of an existing pull request is not.

## In the cloud
Claude Code cloud sessions run `/af:run`, also on a schedule; GitHub Actions runs the terminal loop unattended with
either CLI; a Copilot session on GitHub Actions may push only its own branch; a Copilot cloud sandbox loads no plugins,
so the project needs its own skill or the terminal. Setup and limits:
[Run it in the cloud](../../../README.md#run-it-in-the-cloud).
