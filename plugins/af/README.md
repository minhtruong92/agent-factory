# af: the agent pipeline

A **BA → Dev → Review → QA** pipeline on GitHub issues, as a plugin for Claude Code and GitHub Copilot, on your machine or in the cloud. You talk to the BA agent and approve
requirements; a runner script then lets a dev agent implement each approved issue and a QA agent verify it, with
evidence (screenshots, a criterion-by-criterion review). You stay in control of two gates: approving requirements, and
merging anything bigger than 3 story points.

What the plugin gives you:

| Part | What it is |
|---|---|
| `agents/ba.md`, `dev.md`, `reviewer.md`, `qa.md`, `qc.md`, `qc-triage.md`, `ba-plan.md` | The roles (`reviewer` reads the code before QA; `qc` is QA without the source code; `qc-triage` takes `need-qc` issues, `ba-plan` takes `need-ba` issues). Nothing in them names a language, framework or branch. |
| `scripts/run.sh` | The runner: owns labels, pushes, pull requests, QA reviews, screenshots, merging of small green PRs. |
| `scripts/init.sh`, skill `/af:init` | Sets the pipeline up in any repository (Go, Node, Python or generic presets). |
| skill `/af:ba` | The BA agent inside the current conversation, also in a cloud session. `/af:ba explore-and-build <idea>` asks nothing and builds the idea to the end. |
| skill `/af:checks` | Sets up or upgrades the project's build, lint, test and security checks against `templates/checklist.md`, then opens a pull request. |
| skill `/af:run` | The current session gives each job to a dev or QA **sub-agent** until no issue is left (at most 200 jobs). No extra CLI or login. |
| skill `/af:doctor`, `run.sh doctor`, `run.sh selftest` | Checks before running: tools, logins, branch, labels, and what the real agent CLI is allowed to do. |
| `templates/` | Issue form, PR template, per-stack settings, project notes skeleton, launcher. |
| `test/run-tests.sh` | Checks of the runner, init and launcher, run once per CLI with a fake `gh`, `claude` and `copilot` (no network). |

The rules live **outside the project repository** (in the plugin), so a pull request cannot rewrite the instructions
or the settings of the agent that reviews it. Full description, state machine and limits: [`docs/pipeline.md`](docs/pipeline.md).

## Install

Installation for Claude Code and GitHub Copilot CLI, and how to set up a first project, are in the
[repository README](../../README.md).

## Claude Code or GitHub Copilot CLI

The same plugin, roles, runner and project files work with both. With `/af:run` the agents are sub-agents of the
session you are in, so there is nothing to choose. For the loop in a terminal (`run.sh`), `AGENT_CLI` picks the CLI that
runs the dev and QA agents: `claude` (default) or `copilot`. Set it in the project's `.agents/config`, or for one run:
`AGENT_CLI=copilot scripts/agents/run.sh once`.

Things that differ on Copilot CLI:

- **Login.** Copilot uses `COPILOT_GITHUB_TOKEN`, `GH_TOKEN` or `GITHUB_TOKEN` before its stored login. If you export
  one of the last two for `gh`, give it the Copilot Requests permission or set `COPILOT_GITHUB_TOKEN`.
- **Permissions.** The runner translates its allowlist (`Bash(git status:*)` becomes `shell(git status:*)`), turns the
  built-in GitHub MCP server and the temp directory off, and removes `COPILOT_ALLOW_ALL` from the run. Copilot also
  runs commands it recognises as read-only without asking, and applies approvals you saved earlier in
  `~/.copilot/permissions-config.json`; the deny rules (`gh`, `git push`, `rm`, ...) still win. `selftest` shows what
  is true on your machine.
- **Model.** The roles name none. Set `COPILOT_MODEL` to choose one.
- **Instructions.** Copilot also reads the project's `CLAUDE.md` and `AGENTS.md`.

## Set it up in a project

In the project's repository, in Claude Code or Copilot CLI: `/af:init`. It writes the files below, then fills in
`.agents/project.md` from your README, CI and Makefile, and asks you about anything it cannot tell.
Without the skill: `bash <plugin dir>/scripts/init.sh [--stack go|node|python|generic] [--base-branch main] [--cli claude|copilot]`.

| Created in the project | Holds |
|---|---|
| `.agents/config` | Branch, which commands agents may run, protected paths, which files QA may add. Plain `KEY=value`, never executed. |
| `.agents/project.md` | What the project is, how to run checks, risky areas, how QA takes screenshots. Given to every agent. |
| `.github/ISSUE_TEMPLATE/requirement.yml`, `PULL_REQUEST_TEMPLATE.md` | The issue form the BA follows and the PR layout. |
| `scripts/agents/run.sh` | A launcher that finds the plugin (`$AGENT_PIPELINE_HOME`, then the installed plugin) and runs it. |

Commit these through a pull request: they are protected paths, so a human merges them.

## Use

```bash
claude --agent af:ba      # describe what you want; the BA drafts issues, you approve them
scripts/agents/run.sh labels          # once per repository
scripts/agents/run.sh doctor          # before every session of work; must end with "All required checks passed"
scripts/agents/run.sh                 # the loop: dev, QA, auto-merge of 1-3 point issues, until the queue is empty
scripts/agents/run.sh status | once | sync | reset N | selftest
```

## Where work can start

| You do | What happens |
|---|---|
| Label an issue `ready` | dev → review → QA |
| Label an issue `need-qc` | QC investigates on the base branch first, then `ready`, `need-ba` or `needs-human` |
| Label an issue `need-ba` | the BA splits the idea into `ready` issues, which are built in order |
| `/af:ba explore-and-build <idea>` | `need-ba` on autopilot, run to the end |

A project set up earlier needs the new labels: `scripts/agents/run.sh labels`. If it runs in GitHub Actions, also
change the `if:` line of `.github/workflows/agent-pipeline.yml` to the one in `templates/github/workflows/` (`init`
keeps your file), or `need-qc` and `need-ba` wait for the next scheduled run. Details and what autopilot merges
without you: [`docs/pipeline.md`](docs/pipeline.md#start-with-qc-need-qc).

## QA with or without the source code

`QA_MODE` in `.agents/config`. `init` writes `blackbox`: the developer keeps `qa-env/` (start, stop, how to use), the
runner starts the app and QA tests it without seeing the code. `code` (also when the key is missing, so projects set up
earlier do not change): QA reads the diff and runs the checks itself. To switch an existing project, add
`QA_MODE=blackbox` and the commands QA needs, for example `QA_COMMANDS="curl node"`. What this gives up and how strong
the separation is: [Black-box QA](docs/pipeline.md#black-box-qa-qa_modeblackbox).

## Two ways to run

| | `/af:run` in a session | `scripts/agents/run.sh` in a terminal or CI |
|---|---|---|
| Who runs dev and QA | sub-agents of the session | a new `claude -p` / `copilot -p` for each job |
| Login | the session's own | the CLI must be logged in |
| What keeps agents away from GitHub | their instructions; the runner also refuses to publish if the branch or PR changed under it | a command allowlist: no `gh`, no `git push`, no token |

The second one is stricter. Use it where an agent must not be able to reach GitHub at all.

## What is not verified

- A whole cycle with a real model on real GitHub issues. The tests prove the runner's logic; `selftest` proves the
  few assumptions about the agent CLI; only a live run shows whether the role instructions get the work done.
- The permission allowlist is a guard rail, not a sandbox (see `selftest`). Run it where that is acceptable.
- **Copilot with a real GitHub-hosted model.** The flags, permissions, plugin install and one dev → QA cycle were
  checked with the real Copilot CLI 1.0.129 on Linux, offline, against a scripted stand-in model and a fake `gh`. Not
  checked: real Copilot models following the roles, the exact wording of GitHub's quota errors, macOS. Run `selftest`,
  then one small issue with `AUTO_MERGE=0`. Starting the skills with a slash command in interactive Copilot CLI is
  also unchecked.
- Other agent CLIs (Codex, Gemini) are not supported.
- **The cloud.** Checked in a Claude Code cloud session: `selftest` passes with the real `claude`, `gh api` reads work
  and `gh pr` / `gh issue` are refused there. Not checked: creating a pull request, posting a review and merging from a
  cloud session; getting `af` there from a claude.ai account; Copilot loading the plugin in a session on GitHub
  Actions; `/af:run` in a cloud session or a scheduled run; the runner in a Copilot cloud sandbox; the GitHub Actions
  workflow. Try each on one small issue with `AUTO_MERGE=0`.
- **`/af:run`.** Checked with the real Claude Code 2.1.358 on Linux: one session took two issues through dev and QA with
  `af:dev` and `af:qa` sub-agents, merged the small one and left the big one in `qa-passed` (fake `gh`, local origin).
  Not checked: the same with Copilot.

## Layout

```
.claude-plugin/plugin.json   manifest             agents/    ba, ba-plan, dev, reviewer, qa, qc, qc-triage
scripts/run.sh               the runner           skills/    init, doctor, ba, run
scripts/init.sh              project setup        templates/ presets, project.md, GitHub templates, launcher, workflow
scripts/setup-labels.sh      (via run.sh labels)  test/      run-tests.sh, fakebin/, fixtures/
docs/pipeline.md             full documentation
```
