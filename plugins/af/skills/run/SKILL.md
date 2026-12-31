---
name: run
description: Work through the GitHub issues of the current repository until none is waiting - each one goes to a developer, reviewer, QA, QC or BA sub-agent of this session, and the runner publishes the result. Use when the user asks to process the issues or to start the pipeline.
argument-hint: "[once] [max number of jobs]"
---

You coordinate the pipeline. **Sub-agents do the work**, one at a time. The runner script decides everything about
GitHub: which issue is next, how many attempts it has, the pull request, the QA review and the merge (a small pull
request that passed QA with green CI is merged; a big one, or one touching protected paths, waits for a person).
Running this skill allows exactly that: pushing `agent/*` branches, opening pull requests and merging as the project's
settings say. **Do not implement, review, push, merge or change labels yourself.** Not for a stuck issue either: a change that has not
passed review and QA on its latest commit is not merged.

Arguments given: $ARGUMENTS. `once` means a single job. A number is the most jobs this time; without one, stop after
200 jobs.

**The runner** is `scripts/agents/run.sh`. Where plugins are not loaded (a Copilot cloud sandbox) the project has
`scripts/agents/cloud.sh`; use that one there, with the same arguments. With neither, say that the project has to be
set up with `/af:init` first, and stop.

With `scripts/agents/run.sh`, put `AGENT_PIPELINE_HOME="${AGENT_PIPELINE_HOME:-${CLAUDE_PLUGIN_ROOT}}"` in front of
every runner command below. The project's launcher then uses this copy of the plugin, also where it cannot find it by
itself.

1. Run `<runner> doctor session`. If a line says `FAIL`, explain it with the fix and stop. One exception: if the only
   problem is that this checkout is not on the base branch or is behind it, and `git status` shows no changes, switch to
   the base branch (`git switch <base>`, or `git switch -c <base> --no-track origin/<base>` if there is none), then
   `git merge --ff-only origin/<base>`, and run it again. No agent CLI and no extra login is needed.
2. Repeat:
   1. Run `<runner> next`. It prints `ACTION=`:
      - `idle`: nothing is waiting. Leave the loop.
      - `busy`: another session is working on an issue. Leave the loop and say so.
      - `dev`, `review`, `qa`, `triage` (QC on a `need-qc` issue) or `ba` (planning a `need-ba` issue): a job, with
        `AGENT`, `ISSUE`, `DIR`, `ROLE_FILE` and `PROMPT_FILE`.
   2. Start **one new sub-agent** for the job, with the agent type `af:` plus the `AGENT` value (`af:dev`, `af:reviewer`, `af:qa`, `af:qc`, `af:qc-triage` or `af:ba-plan`)
      if your tool list has it and a general one otherwise. Its task, with the paths filled in: "Read ROLE_FILE and then PROMPT_FILE, and follow them.
      Work only inside DIR." Give it nothing else, and wait for it to finish. A review or QA sub-agent is always a
      new one: it must not have seen how the code was written.
   3. Hand its last `RESULT:` line to the runner, unchanged, through a quoted here-document:

      ```bash
      <runner> finish ISSUE <<'RESULT'
      RESULT: ...
      RESULT
      ```

      After a dev job `finish` also runs the project's `.agents/checks.sh`, which can take many minutes: give the
      command a long time limit or run it in the background, and do not interrupt it.
      If `finish` fails, stop the loop and report what it said (for example that this session may not push `agent/*`
      branches). If the sub-agent ended without such a line, hand over its last words as they are. Only if no sub-agent could be started at
      all, run `<runner> abort ISSUE` instead and stop: that does not count as an attempt.
3. Report with `<runner> status`: what was merged, what waits in `qa-passed` for the user, and what is in
   `needs-human` and why.

Running it again is safe: it continues from the labels and counters on the issues. If it says another run is active,
do not remove the lock unless no `run.sh` process is running.

For a loop that runs outside a session (its own `claude -p` or `copilot -p` agents, which need their own login), the
user can start `scripts/agents/run.sh` in a terminal.
