#!/usr/bin/env bash
# Create (or update) the labels used by the agent pipeline. Safe to re-run.
set -euo pipefail

REPO=${REPO:-$(gh api 'repos/{owner}/{repo}' --jq .full_name)}

label() { # name color description
  # create, or update when it exists already
  gh api -X POST "repos/$REPO/labels" -f name="$1" -f color="$2" -f description="$3" >/dev/null 2>&1 \
    || gh api -X PATCH "repos/$REPO/labels/$1" -f color="$2" -f description="$3" >/dev/null
  echo "ok  $1"
}

label need-ba      006b75 "BA agent: explore this idea and plan it into issues"
label need-qc      006b75 "QC agent: investigate on the base branch before any development"
label epic         c5def5 "An idea split into issues; closed when they are done (set by run.sh)"
label autopilot    5319e7 "Explore-and-build: also merge without CI and merge qa-env/ changes (needs REVIEW_STEP=1)"
label requirement  0e8a16 "Drafted by the BA agent, waiting for your approval"
label ready        1d76db "Approved: the dev agent may start"
label in-progress  fbca04 "Dev agent is working on it (set by run.sh)"
label code-review  5319e7 "PR open, reviewer agent will read the code before QA (set by run.sh)"
label in-review    5319e7 "PR open, QA agent will review (set by run.sh)"
label needs-fix    d93f0b "Review or QA failed: dev agent will address the findings"
label qa-passed    0e8a16 "QA passed: waiting for your review and merge"
label needs-human  b60205 "Agents are stuck or out of attempts: look at the issue comments"

# Story points, set by the BA agent. 1-3: the pipeline may merge after QA + green CI. 4+: a human merges.
label points-1 c5def5 "Estimate: about 1 hour"
label points-2 c5def5 "Estimate: about 4 hours"
label points-3 c5def5 "Estimate: about 1 day"
label points-4 fef2c0 "Estimate: about 2 days (human approves)"
label points-5 fef2c0 "Estimate: about 3 days (human approves)"
label points-6 fbca04 "Estimate: about 1 week (human approves)"
label points-7 b60205 "Estimate: more than 1 week: must be split, dev agent will not start"
