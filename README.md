# agent-factory

Reusable agent workflows, packaged as plugins for **Claude Code** and **GitHub Copilot CLI**. This repository is a
plugin marketplace: add it once on a machine, then install any plugin from it.

| Plugin | What it does |
|---|---|
| [`af`](plugins/af/) | A BA → Dev → QA pipeline on GitHub issues (the "agent pipeline"). Commands are `/af:init`, `/af:ba`, `/af:run`, `/af:doctor`. |

## How af works

```
you + BA agent  ──▶  Dev agent  ──▶  QA agent  ──▶  merge
 (requirement)       (opens PR)      (verdict)      (automatic for 1-3 story points, you for the rest)
```

You describe what you want to the BA agent and approve the issues it drafts. A runner script then lets a Dev agent
implement each approved issue and a QA agent verify it. The runner is the only thing that writes to GitHub; the agents
have no `gh` and cannot push. See [the full description](plugins/af/docs/pipeline.md).

## Requirements

- macOS or Linux (Windows is not tested), or a cloud: see [Run it in the cloud](#run-it-in-the-cloud).
- [Claude Code](https://code.claude.com) or [GitHub Copilot CLI](https://github.com/github/copilot-cli), logged in.
- `gh` (logged in with `gh auth login`), `git`, `jq`.
- macOS: `brew install gh jq coreutils` (`coreutils` provides the time limit for agent runs).

## Install

A plugin is installed per machine and user, so repeat this on every machine or account that runs the pipeline.

### Claude Code

```bash
claude plugin marketplace add minhtruong92/agent-factory
claude plugin install af@agent-factory
claude plugin list
```

`claude plugin list` must show `af@agent-factory`. Restart Claude Code if it was already open.

### GitHub Copilot CLI

```bash
npm install -g @github/copilot
copilot login
copilot plugin marketplace add minhtruong92/agent-factory
copilot plugin install af@agent-factory
copilot plugin list
```

## Set up a project

Run these inside the repository of the project.

**1. Create the project files.**

With Claude Code, open `claude` and run:

```
/af:init
```

With Copilot CLI, run the script of the installed plugin:

```bash
bash ~/.copilot/installed-plugins/agent-factory/af/scripts/init.sh --cli copilot
```

If you set `COPILOT_HOME`, use that folder instead of `~/.copilot`. The script detects the stack (Go, Node, Python or generic). Options: `--stack`, `--base-branch`, `--cli`, `--actions`.

**2. Complete `.agents/project.md`** (what the project is, how to run the checks, risky areas, how to take
screenshots) and check `.agents/config`. The `/af:init` skill fills these in for you; after the script,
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
claude --agent af:ba          # Claude Code
copilot --agent=af:ba         # Copilot CLI
```

Then let the pipeline work. Inside a session, `/af:run` does it (`/af:run once` for a single item). In a terminal:

```bash
scripts/agents/run.sh                     # until the queue is empty, a usage limit is hit, or after 200 agent runs
scripts/agents/run.sh status              # what is waiting in each state
```

Each run uses the account that is logged in on that machine, so it counts against that account's usage.

To switch a project between the two CLIs, set `AGENT_CLI=claude` or `AGENT_CLI=copilot` in `.agents/config`.

## Run it in the cloud

| Where | What works there |
|---|---|
| Claude Code cloud session (claude.ai/code) | Everything: `/af:init`, `/af:ba`, and the runner with `AGENT_CLI=claude`. |
| Copilot session on GitHub Actions (issue assigned to Copilot, `@copilot`) | The plugin's agents and skills are loaded. **The runner loop does not run there**: the agent can push only its own branch and cannot merge. |
| Copilot cloud sandbox (`copilot --cloud`, or "Cloud" on GitHub) | **Plugins are not loaded.** The runner can be started from the sandbox's terminal (not tried yet). |
| GitHub Actions | The runner loop, unattended, with `AGENT_CLI=claude` or `copilot`. |

### Claude Code cloud session

A cloud session does not see plugins installed on your computer, and does not add marketplaces that a repository
declares. Add the plugin to your claude.ai account once: at
[claude.ai/customize/plugins](https://claude.ai/customize/plugins) add the marketplace `minhtruong92/agent-factory`,
turn on `af`, then start a new session on your project. There:

1. `/af:init` (once), and merge the new files into the base branch.
2. `/af:ba` to write requirements.
3. `/af:run`. Typing it is your permission for the runner to push `agent/*` branches, open pull requests and merge as
   the pipeline decides.

`gh`, `git`, `jq` and Chrome are preinstalled, and `gh` is already logged in as you. The machine is thrown away after a
while; the attempt counters are on the issues, so nothing important is lost. If it stops in the middle of a run, an
issue can stay `in-progress`: put `ready` or `needs-fix` back.

### Copilot on GitHub Actions

`init.sh` writes `.github/copilot/settings.json`, which turns `af` on for Copilot in this repository. Merge it into the
default branch. If `init` ran before this file existed, run it again: it keeps your other files.

### Copilot cloud sandbox

A cloud sandbox does not load plugins, so there is no `/af:run` there. Open the session's **terminal** and start the
runner from a clone of this repository. The project must have been set up with `init.sh` already. **A full run has not been
tried in a real sandbox yet**; `run.sh doctor` and `run.sh selftest` show what is missing.

```bash
unset GH_TOKEN GITHUB_TOKEN        # log in as yourself, so the pull requests and issues are handled by your account
unset GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM   # the sandbox points them at /dev/null; writing there breaks it
BROWSER=true gh auth login --web            # enter the code at github.com/login/device on your own machine
gh auth setup-git
command -v copilot || npm install -g @github/copilot
copilot login
git clone https://github.com/minhtruong92/agent-factory ~/agent-factory
export AGENT_PIPELINE_HOME=~/agent-factory/plugins/af AGENT_CLI=copilot
git switch main && git pull        # your project's base branch
scripts/agents/run.sh doctor
scripts/agents/run.sh selftest
scripts/agents/run.sh
```

Run the runner from that same terminal, so it gets the same git settings. Logging in inside the session keeps your
tokens out of the repository's **Agents** secrets, which every cloud session on that repository receives.

### GitHub Actions

```bash
bash <plugin dir>/scripts/init.sh --actions          # adds .github/workflows/agent-pipeline.yml
```

Merge it into the default branch and add the repository secrets named at the top of the file. It runs when an issue
gets the `ready` label, every three hours, and on demand. Add to the workflow whatever your checks need (Go, Python,
`npm ci`, ...). Commands that agents run are code of your project: on the same machine they can read the tokens of the
job, so give the token this one repository only and keep branch protection on.

### Only one runner at a time

The lock that stops two runs is per clone; the worktrees of a clone share it. Do not run the pipeline for one
repository from two clones or two machines at once.

## Update and uninstall

| | Claude Code | Copilot CLI |
|---|---|---|
| Update | `claude plugin marketplace update agent-factory` then `claude plugin update af@agent-factory` | `copilot plugin marketplace update agent-factory` then `copilot plugin update af@agent-factory` |
| Uninstall | `claude plugin uninstall af@agent-factory` | `copilot plugin uninstall af@agent-factory` |

**When you change the plugin, raise `version` in `plugins/af/.claude-plugin/plugin.json`** (1.1.0 → 1.1.1 for a fix,
1.2.0 for something new). Claude Code only updates an installed plugin when this number changes. Copilot CLI takes the
new files either way, so without a new number two people can run different code under the same version.

## Upgrading from `agent-pipeline`

The plugin was renamed to `af`. In Claude Code (use `copilot` for Copilot CLI):

```bash
claude plugin uninstall agent-pipeline@agent-factory
claude plugin marketplace update agent-factory
claude plugin install af@agent-factory
```

In each project that already uses it, delete the old launcher and run `init` again: it writes the new one and keeps
your other files.

```bash
rm scripts/agents/run.sh
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| `The af plugin was not found` | Install the plugin on this machine, or point `AGENT_PIPELINE_HOME` at `plugins/af` in a checkout of this repository. |
| Copilot fails to authenticate although `copilot login` worked | `GH_TOKEN` or `GITHUB_TOKEN` takes precedence. Unset it, or set `COPILOT_GITHUB_TOKEN`. |
| Merged PRs do not close their issues | Make the pipeline's `BASE_BRANCH` the repository's default branch. |
| An issue went to `needs-human` | Read the runner's comment on the issue, fix the cause, then `scripts/agents/run.sh reset N`. |

## Status

The tests cover the runner with fake `gh`, `claude` and `copilot`. Real model behaviour is not covered by them: run
`selftest` and try one small issue first. Details in
[What is not verified](plugins/af/README.md#what-is-not-verified).

## Development

```bash
plugins/af/test/run-tests.sh      # no network, no accounts needed
```

```
.claude-plugin/marketplace.json    the list of plugins in this repository (read by both CLIs)
plugins/<name>/                    one folder per plugin
```

To add a plugin, create `plugins/<name>/.claude-plugin/plugin.json` and add an entry to `marketplace.json`.
