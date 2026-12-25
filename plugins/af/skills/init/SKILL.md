---
name: init
description: Set the BA → Dev → QA agent pipeline up in the current repository (settings, project notes for the agents, issue and PR templates, launcher script). Use when the user wants to install or set up the pipeline in a project.
argument-hint: "[stack: go|node|python|generic] [base branch]"
disable-model-invocation: true
---

You are setting up the agent pipeline in the repository you are working in. Work in this order and keep the
user informed in plain words.

## 1. Run the setup script
Run it from the repository (add `--stack` / `--base-branch` only if the user gave them: $ARGUMENTS; add `--actions` only if the user wants the
pipeline to run unattended in GitHub Actions):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/init.sh"
```

If you are running in GitHub Copilot CLI, add `--cli copilot`, so that the dev and QA agents run on Copilot. There,
`CLAUDE_PLUGIN_ROOT` is not filled in: use the folder two levels above this skill's base directory instead (it is
the one that contains `scripts/init.sh`).

It auto-detects the stack, writes `.agents/config`, `.agents/project.md`, the issue form, the PR template the
launcher `scripts/agents/run.sh` and `.github/copilot/settings.json` (turns the plugin on for Copilot in the cloud), and never overwrites an existing file. If it reports that it is not inside a git
repository, stop and tell the user.

## 2. Complete `.agents/project.md` from the repository itself
Read what is really there: `README`, `CLAUDE.md`, CI workflow files under `.github/workflows/`, `Makefile`,
`package.json` scripts, `pyproject.toml`, `go.mod`, the folder layout. Then replace every `TODO` and delete the
leading comment:
- **About the project**: what it is, main technology, and what input is hostile (for QA).
- **High-risk areas**: authentication, authorization, payments, personal data, secrets, destructive actions, whatever
  this project has.
- **Checks**: only commands that CI or the Makefile actually run. Never invent a command. If you cannot tell, ask.
- **What must never be committed**: from `.gitignore` and the README.
- **Visual evidence**: if there is a UI, how to start it with mock or test data and how to log in; otherwise say it has nothing to screenshot.

## 3. Align the other generated files
- `.agents/config`: every command the Checks use must be in `AGENT_COMMANDS` (names only). Add deploy or security
  directories you found (`deploy/`, `infra/`, auth code, release scripts) to `AUTO_MERGE_DENY`, so a human always
  reviews them. Keep `TEST_FILE_REGEX` matching how this project names its tests.
- `QA_MODE` in `.agents/config`: with `blackbox` (the default) QA never sees the code and the developer keeps
  `qa-env/up.sh`, `down.sh` and `README.md`. Tell the user that the first issue creates them and that its pull request
  is merged by a person. A project with nothing that can be run from outside (a library) needs `code`.
- `.github/ISSUE_TEMPLATE/requirement.yml`: set the **Area** dropdown to this project's real areas.
- `.github/PULL_REQUEST_TEMPLATE.md`: make the test plan match the Checks.

## 4. Hand over
Show the user a short summary: which files were created and which already existed, and the three or four decisions
you made that they should look at (commands allowed, protected paths, areas). Then give them these next steps:

1. Review, commit and merge the new files into the base branch through a pull request. They are protected paths on
   purpose, so a human merges them. **Do not commit or push anything yourself unless the user asks.**
2. On the machine that will run the pipeline, on the base branch and up to date:
   `scripts/agents/run.sh labels`, then `scripts/agents/run.sh doctor` until no `FAIL` is left, then
   `DRY_RUN=1 scripts/agents/run.sh once`, then the first live run with `AUTO_MERGE=0 scripts/agents/run.sh once`.
3. Requirements are written with the BA agent: `claude --agent af:ba`, or with Copilot
   `copilot --agent=af:ba`. Inside a session, also in the cloud: `/af:ba`.
