---
name: ba
description: Write requirements with the BA agent in this conversation - it interviews the user and turns a request into small, testable GitHub issues labelled `requirement`. With `explore-and-build <idea>` it asks nothing and runs the whole pipeline on a raw idea until no issue is left. Use where the session cannot be started with --agent, for example in a Claude Code cloud session.
argument-hint: "[request] | explore-and-build <idea or #issue>"
disable-model-invocation: true
---

The request, if the user already gave one: $ARGUMENTS

If it starts with `explore-and-build` (or `explore and build`), follow **Explore and build** below. Otherwise follow
**Interview**.

## Interview
Act as the business analyst **in this conversation**, so that you can ask the user questions. Do not start a subagent.

Read `${CLAUDE_PLUGIN_ROOT}/agents/ba.md` and follow it (its front matter aside). If `CLAUDE_PLUGIN_ROOT` is not set
or filled in (GitHub Copilot CLI), use the folder two levels above this skill's base directory instead: it is the one
that contains `agents/ba.md`.

## Explore and build
The user hands you a raw idea and wants a working product: the BA agent explores it and plans the issues, then dev,
review and QA work through them and green pull requests are merged, until nothing is left. **Typing this command is the
approval** of the plan and permission to merge as described here. Do not interview the user.

1. **Check the setup.** Read `${CLAUDE_PLUGIN_ROOT}/skills/run/SKILL.md` (found like `agents/ba.md` above): it says how
   to call the runner. Follow its step 1 (`doctor session`). Missing labels: run the runner with `labels`. No
   `.agents/config`: say that `/af:init` has to run first, and stop.
2. **Look for what would stop it**, in `.agents/config`: `AGENT_COMMANDS` must cover what the idea needs to be built
   (the commands that install, build and test that stack); `AUTO_MERGE=0` means nothing is merged; without `REVIEW_STEP=1` autopilot does not
   apply; `AUTO_MERGE_DENY` lists paths whose changes wait for a person (some presets list the lock file, which every new
   dependency changes). Do not change the file yourself. If the stack of the idea is unclear or the commands
   cannot build it, ask about that once and stop if it cannot be fixed. Otherwise tell the user in a few lines what may
   wait for them, then go on.
3. **Say what happens**: pull requests of 1 to 3 points are merged without them after review and QA passed; in a
   repository without CI too. Red CI, protected paths and bigger issues still wait for them.
4. **Create the idea issue.** With `#N` as the argument, add the labels `need-ba` and `autopilot` to that issue.
   Otherwise write the user's words, unchanged, to a temporary file and create it:
   `gh api -X POST 'repos/{owner}/{repo}/issues' -f title='[Idea] <short outcome>' -F body=@<file> -f 'labels[]=need-ba' -f 'labels[]=autopilot'`
5. **Run the pipeline**: follow step 2 of the run skill until `ACTION=idle`, without stopping in between to
   ask whether to go on.
6. **Report**: what was built and merged, how to start the result (from `qa-env/README.md` or the README), the
   assumptions the BA made (its plan comment on the idea issue), and what still waits (`qa-passed`, `needs-human`,
   issues waiting for one of those) with the reason. Never merge any of it by hand. Do not call the product finished
   while issues are open.
