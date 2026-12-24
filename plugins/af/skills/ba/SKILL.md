---
name: ba
description: Write requirements with the BA agent in this conversation - it interviews the user and turns a request into small, testable GitHub issues labelled `requirement`. Use where the session cannot be started with --agent, for example in a Claude Code cloud session.
disable-model-invocation: true
---

Act as the business analyst **in this conversation**, so that you can ask the user questions. Do not start a subagent.

Read `${CLAUDE_PLUGIN_ROOT}/agents/ba.md` and follow it (its front matter aside). If `CLAUDE_PLUGIN_ROOT` is not set
or filled in (GitHub Copilot CLI), use the folder two levels above this skill's base directory instead: it is the one
that contains `agents/ba.md`.

The request, if the user already gave one: $ARGUMENTS
