# agent-factory

Reusable agent workflows, packaged as plugins for **Claude Code** and **GitHub Copilot CLI**. This repository is a
plugin marketplace: add it once on a machine, then install any plugin from it.

| Plugin | What it does |
|---|---|
| [`agent-pipeline`](plugins/agent-pipeline/) | A BA → Dev → QA pipeline on GitHub issues. |

## How agent-pipeline works

```
you + BA agent  ──▶  Dev agent  ──▶  QA agent  ──▶  merge
 (requirement)       (opens PR)      (verdict)      (automatic for 1-3 story points, you for the rest)
```

You describe what you want to the BA agent and approve the issues it drafts. A runner script then lets a Dev agent
implement each approved issue and a QA agent verify it. The runner is the only thing that writes to GitHub; the agents
have no `gh` and cannot push. See [the full description](plugins/agent-pipeline/docs/pipeline.md).

## Requirements

- macOS or Linux (Windows is not tested).
- [Claude Code](https://code.claude.com) or [GitHub Copilot CLI](https://github.com/github/copilot-cli), logged in.
- `gh` (logged in with `gh auth login`), `git`, `jq`.
- macOS: `brew install gh jq coreutils` (`coreutils` provides the time limit for agent runs).

## Install

A plugin is installed per machine and user, so repeat this on every machine or account that runs the pipeline.

### Claude Code

```bash
claude plugin marketplace add minhtruong92/agent-factory
claude plugin install agent-pipeline@agent-factory
claude plugin list
```

`claude plugin list` must show `agent-pipeline@agent-factory`. Restart Claude Code if it was already open.

### GitHub Copilot CLI

```bash
npm install -g @github/copilot
copilot login
copilot plugin marketplace add minhtruong92/agent-factory
copilot plugin install agent-pipeline@agent-factory
copilot plugin list
```

## Set up a project

Run these inside the repository of the project.

**1. Create the project files.**

With Claude Code, open `claude` and run:

```
/agent-pipeline:init
```

With Copilot CLI, run the script of the installed plugin:

```bash
bash ~/.copilot/installed-plugins/agent-factory/agent-pipeline/scripts/init.sh --cli copilot
```

If you set `COPILOT_HOME`, use that folder instead of `~/.copilot`. The script detects the stack (Go, Node, Python or generic). Options: `--stack`, `--base-branch`, `--cli`.

**2. Complete `.agents/project.md`** (what the project is, how to run the checks, risky areas, how to take
screenshots) and check `.agents/config`. The `/agent-pipeline:init` skill fills these in for you; after the script,
do it by hand or ask your agent to.

**3. Merge the new files into the base branch through a pull request.** The runner reads its rules from your local
checkout of that branch.

**4. On the base branch, up to date, check the setup:**

```bash
scripts/agents/run.sh labels      # once per repository: creates the pipeline labels
scripts/agents/run.sh doctor      # fix every FAIL
scripts/agents/run.sh selftest    # one tiny model call: proves what the agents may and may not do
```

**5. First live run, with auto-merge off, on one small issue labelled `ready` with a `points-1` to `points-7` label:**

```bash
DRY_RUN=1 scripts/agents/run.sh once       # shows what would happen
AUTO_MERGE=0 scripts/agents/run.sh once    # Dev opens the PR
AUTO_MERGE=0 scripts/agents/run.sh once    # QA reviews it
```

Read the pull request, the QA review and the logs in `.agent-state/logs/` before you turn auto-merge on.

## Daily use

Write requirements with the BA agent:

```bash
claude --agent agent-pipeline:ba          # Claude Code
copilot --agent=agent-pipeline:ba         # Copilot CLI
```

Then let the pipeline work:

```bash
scripts/agents/run.sh                     # until the queue is empty or a usage limit is hit
scripts/agents/run.sh status              # what is waiting in each state
```

Each run uses the account that is logged in on that machine, so it counts against that account's usage.

To switch a project between the two CLIs, set `AGENT_CLI=claude` or `AGENT_CLI=copilot` in `.agents/config`.

## Update and uninstall

| | Claude Code | Copilot CLI |
|---|---|---|
| Update | `claude plugin marketplace update agent-factory` then `claude plugin update agent-pipeline@agent-factory` | `copilot plugin marketplace update agent-factory` then `copilot plugin update agent-pipeline@agent-factory` |
| Uninstall | `claude plugin uninstall agent-pipeline@agent-factory` | `copilot plugin uninstall agent-pipeline@agent-factory` |

## Troubleshooting

| Symptom | Fix |
|---|---|
| `The agent-pipeline plugin was not found` | Install the plugin on this machine, or point `AGENT_PIPELINE_HOME` at `plugins/agent-pipeline` in a checkout of this repository. |
| Copilot fails to authenticate although `copilot login` worked | `GH_TOKEN` or `GITHUB_TOKEN` takes precedence. Unset it, or set `COPILOT_GITHUB_TOKEN`. |
| Merged PRs do not close their issues | Make the pipeline's `BASE_BRANCH` the repository's default branch. |
| An issue went to `needs-human` | Read the runner's comment on the issue, fix the cause, then `scripts/agents/run.sh reset N`. |

## Status

The tests cover the runner with fake `gh`, `claude` and `copilot`. Real model behaviour is not covered by them: run
`selftest` and try one small issue first. Details in
[What is not verified](plugins/agent-pipeline/README.md#what-is-not-verified).

## Development

```bash
plugins/agent-pipeline/test/run-tests.sh      # no network, no accounts needed
```

```
.claude-plugin/marketplace.json    the list of plugins in this repository (read by both CLIs)
plugins/<name>/                    one folder per plugin
```

To add a plugin, create `plugins/<name>/.claude-plugin/plugin.json` and add an entry to `marketplace.json`.
