---
name: doctor
description: Check that the agent pipeline can run in the current repository (tools, GitHub login, labels, branch, settings) and explain how to fix each problem. Use before the first run, after a failed run, or when the user asks whether the pipeline is ready.
---

Run the pipeline's own checks from the repository. They only read; nothing is changed:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/run.sh" doctor
```

If `CLAUDE_PLUGIN_ROOT` is not set or filled in (GitHub Copilot CLI), use the folder two levels above this skill's
base directory instead: it is the one that contains `scripts/run.sh`.

Then report in plain words, grouped as **must fix** (`FAIL`), **good to know** (`WARN`) and **fine** (`ok`, one line
for all of them). For every `FAIL` and `WARN` say what it means for the user and the exact fix. Typical ones:

- not on the base branch / behind origin: `git switch <base> && git pull`. The runner takes its settings from this
  checkout, so running from a feature branch or an old clone means running old settings.
- labels missing: `scripts/agents/run.sh labels` (creates them; safe to repeat).
- `gh` not logged in: `gh auth login` (token needs Contents, Issues, Pull requests: write and Actions: read).
- issues left `in-progress` after a crash: swap the label back to `ready` or `needs-fix`, then
  `scripts/agents/run.sh reset <issue number>`.
- no `.agents/config` or `.agents/project.md`: run `/agent-pipeline:init`.

`doctor` does not start an agent. To prove what the real agent CLI may and may not do on this machine, the user can also
run `scripts/agents/run.sh selftest` (one tiny model call); suggest it before a first live run.

Do not change labels, settings or GitHub yourself; tell the user the command and let them run it. If every check
passes, say so and give the next step (`DRY_RUN=1 scripts/agents/run.sh once`).
