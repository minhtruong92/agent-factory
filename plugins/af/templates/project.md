<!--
  Facts about THIS project, given to the dev and QA agents by the runner (and read by the BA agent).
  Replace every TODO with something true, then delete this comment. Keep it short: the agents read it every run.
  Never put secrets here. It is read from the base branch, so changing it always goes through a pull request.
-->
This file is given to the dev and QA agents by the agent-pipeline runner. It describes this project; the agent role
files hold only what is true for every project.

## About the project
TODO: two or three sentences. What it is, who uses it, the main technology. Say what kind of input is hostile (for
example "everything users upload", "everything the scanner reads") so QA tests for it.

## High-risk areas
Anything that touches these is estimated at 4 points or more, so a human always reviews it.
TODO: list them (authentication, authorization, payments, personal data, secrets, deleting data, ...).

## Checks
Run these before you finish (the same as CI):
@CHECKS@

TODO: list what must never be committed (build output, dependency folders, `.env`, keys, data files).

## Pull request
Follow `.github/PULL_REQUEST_TEMPLATE.md` (read it with the Read tool) for the PR body.

## Visual evidence (QA screenshots)
<!-- With QA_MODE=blackbox the developer puts how to start the app into qa-env/, and QA only uses it. -->
TODO: if the project has a UI, say exactly how QA starts it with mock or test data and how to take screenshots with
the Chrome whose path the prompt gives (build command, the command that starts the app, which URL, how to log in).
If it has no UI, replace this whole section with: "This project has nothing that can be screenshotted."
