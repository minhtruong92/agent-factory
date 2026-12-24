---
name: run
description: Run the agent pipeline loop in the current repository - the dev and QA agents take turns on the GitHub issues until none is left to handle (at most 200 agent runs). Use when the user asks to process the issues or to start the pipeline.
argument-hint: "[once] [max number of agent runs]"
disable-model-invocation: true
---

The user is asking you to run the pipeline. Its runner does all of the work: it starts the dev and QA agents itself,
and it pushes `agent/*` branches, opens pull requests, posts reviews and merges the small ones that pass, as the
project's settings say. Running this skill allows exactly that. **Do not implement, review or merge anything yourself.**

Arguments given: $ARGUMENTS. `once` means handle a single item. A number is the most agent runs this time (put
`MAX_ACTIONS=<number>` in front of the command); without one the runner stops after 200.

1. `scripts/agents/run.sh` must exist. If it does not, say that the project has to be set up with `/af:init` first,
   and stop.
2. Run `scripts/agents/run.sh doctor`. If a line says `FAIL`, explain it with the fix and stop. One exception: if the
   only problem is that this checkout is not on the base branch or is behind it, and `git status` shows no changes,
   switch to the base branch, `git pull --ff-only`, and run doctor again.
3. Start the loop in the background, because it can take hours and a shell tool's time limit would cut it off. Use
   your shell tool's background mode if it has one with no limit that would end the run, otherwise:

   ```bash
   mkdir -p .agent-state && nohup scripts/agents/run.sh >>.agent-state/run.log 2>&1 &
   ```

   With the argument `once`, use `scripts/agents/run.sh once`.
4. Tell the user that it is running and where the log is. When they ask, or when it ends, report from
   `.agent-state/run.log` (or the background output) and `scripts/agents/run.sh status`: what was merged, what waits
   in `qa-passed` for them, and what is in `needs-human` and why.

Running it again is safe: it continues from the labels and counters on the issues. If it says another run is active,
do not remove the lock unless no `run.sh` process is running.
