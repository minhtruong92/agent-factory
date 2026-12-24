#!/usr/bin/env bash
# Sets the agent pipeline up in the current git repository. Safe to re-run: existing files are kept unless --force.
#
#   init.sh [--stack go|node|python|generic] [--base-branch NAME] [--cli claude|copilot] [--actions] [--force]
#
# Creates (all inside the repository, nothing outside it):
#   .agents/config                          pipeline settings, from the preset of the stack
#   .agents/project.md                      facts for the agents (checks, risks, how to take screenshots), to be completed
#   .github/ISSUE_TEMPLATE/requirement.yml  the issue form the BA agent follows
#   .github/PULL_REQUEST_TEMPLATE.md
#   scripts/agents/run.sh                   launcher that finds this plugin and runs its runner
#   .github/copilot/settings.json           turns this plugin on for Copilot cloud agent (and Copilot CLI) in this repository
#   .github/workflows/agent-pipeline.yml    only with --actions: runs the pipeline in GitHub Actions
# and adds /.agent-state/ and /.worktrees/ to .gitignore.
set -euo pipefail

SELF=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
T=$SELF/../templates
stack="" base="" cli="" force=0 actions=0
while (($#)); do
  case $1 in
    --stack) stack=${2:-}; shift 2 ;;
    --base-branch) base=${2:-}; shift 2 ;;
    --cli) cli=${2:-}; shift 2 ;;
    --force) force=1; shift ;;
    --actions) actions=1; shift ;;
    -h|--help) sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
done

if ! ROOT=$(git rev-parse --show-toplevel 2>/dev/null); then echo "Run this inside the git repository you want to set up." >&2; exit 2; fi
cd "$ROOT"

if [[ -z $stack ]]; then
  if   [[ -f go.mod ]]; then stack=go
  elif [[ -f package.json ]]; then stack=node
  elif [[ -f pyproject.toml || -f requirements.txt || -f setup.py ]]; then stack=python
  else stack=generic; fi
  detected=" (detected)"
else detected=""; fi
[[ -f $T/presets/$stack.config ]] || { echo "No preset for stack '$stack' (go, node, python, generic)." >&2; exit 2; }

if [[ -z $base ]]; then
  base=$(git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##' || true)
  [[ -n $base ]] || base=$(git branch --show-current 2>/dev/null || true)
  [[ -n $base ]] || base=main
fi
[[ $base =~ ^[A-Za-z0-9][A-Za-z0-9._/-]*$ ]] || { echo "'$base' is not a plain branch name." >&2; exit 2; }
cli=${cli:-claude}
[[ $cli == claude || $cli == copilot ]] || { echo "--cli must be claude or copilot, not '$cli'." >&2; exit 2; }

case $stack in
  go)      checks='- `go vet ./... && go test -race ./...`'
           test_plan='- [ ] `go vet ./... && go test -race ./...`' ;;
  node)    checks='- `npm ci && npm test` (add `npm run build` / `npm run lint` if CI runs them)'
           test_plan='- [ ] `npm ci && npm test`' ;;
  python)  checks='- `pytest` (add your linter / type checker if CI runs them)'
           test_plan='- [ ] `pytest`' ;;
  *)       checks='- TODO: the command(s) CI runs, one per line'
           test_plan='- [ ] TODO: commands run and tests added' ;;
esac

made=(); kept=()
put() { # source dest [mode]   (placeholders already substituted into $src by the caller when needed)
  local src=$1 dest=$2 mode=${3:-}
  if [[ -e $dest && $force == 0 ]]; then kept+=("$dest"); return 0; fi
  mkdir -p "$(dirname "$dest")"
  cp "$src" "$dest"
  [[ -z $mode ]] || chmod "$mode" "$dest"
  made+=("$dest")
}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

sed -e "s/^BASE_BRANCH=.*/BASE_BRANCH=$base/" -e "s/^AGENT_CLI=.*/AGENT_CLI=$cli/" "$T/presets/$stack.config" >"$tmp/config"
put "$tmp/config" .agents/config

awk -v checks="$checks" '{ if ($0 == "@CHECKS@") print checks; else print }' "$T/project.md" >"$tmp/project.md"
put "$tmp/project.md" .agents/project.md

put "$T/github/ISSUE_TEMPLATE/requirement.yml" .github/ISSUE_TEMPLATE/requirement.yml
put "$T/github/ISSUE_TEMPLATE/config.yml" .github/ISSUE_TEMPLATE/config.yml
awk -v plan="$test_plan" '{ if ($0 == "@TEST_PLAN@") print plan; else print }' "$T/github/PULL_REQUEST_TEMPLATE.md" >"$tmp/pr.md"
put "$tmp/pr.md" .github/PULL_REQUEST_TEMPLATE.md
put "$T/run-wrapper.sh" scripts/agents/run.sh +x

# Copilot cloud agent reads its plugins from the repository. An existing file is kept and only gets the two entries.
settings=.github/copilot/settings.json
if [[ ! -e $settings ]]; then put "$T/github/copilot/settings.json" "$settings"
elif command -v jq >/dev/null 2>&1 && jq --slurpfile add "$T/github/copilot/settings.json" '
       .extraKnownMarketplaces = ($add[0].extraKnownMarketplaces + (.extraKnownMarketplaces // {}))
     | .enabledPlugins = ($add[0].enabledPlugins + (.enabledPlugins // {}))' "$settings" >"$tmp/copilot.json" 2>/dev/null; then
  if [[ $(jq -S . "$settings") == "$(jq -S . "$tmp/copilot.json")" ]]; then kept+=("$settings")
  else cp "$tmp/copilot.json" "$settings"; made+=("$settings (+ the af plugin)"); fi
else
  echo "warning: $settings could not be updated (needs jq and plain JSON): add the af plugin to it by hand" >&2
fi

if (( actions )); then
  sed -e "s#@BASE_BRANCH@#$base#g" "$T/github/workflows/agent-pipeline.yml" >"$tmp/workflow.yml"
  put "$tmp/workflow.yml" .github/workflows/agent-pipeline.yml
fi

touch .gitignore
for line in /.agent-state/ /.worktrees/; do
  grep -qxF "$line" .gitignore || { printf '%s\n' "$line" >>.gitignore; made+=(".gitignore (+ $line)"); }
done

echo "Agent pipeline set up in $ROOT (stack: $stack$detected, base branch: $base, agent CLI: $cli)"
if [[ $cli == copilot ]]; then assistant="Copilot CLI"; ba="copilot --agent=af:ba"
else assistant="Claude Code"; ba="claude --agent af:ba"; fi
if ((${#made[@]})); then printf '  created  %s\n' "${made[@]}"; fi
if ((${#kept[@]})); then printf '  kept     %s (already there; --force overwrites)\n' "${kept[@]}"; fi
cat <<NEXT

Next:
  1. Complete .agents/project.md (every TODO) and check .agents/config. In $assistant, /af:init does this for you.
  2. Review, commit and merge these files into $base through a pull request (they are protected paths: a human merges them).
  3. On the machine that will run the pipeline, on $base and up to date:
       scripts/agents/run.sh labels      # one time: creates the pipeline labels on GitHub
       scripts/agents/run.sh doctor      # must end with "All required checks passed"
       DRY_RUN=1 scripts/agents/run.sh once
       scripts/agents/run.sh selftest    # one tiny model call: proves what the agents may and may not do
       AUTO_MERGE=0 scripts/agents/run.sh once     # first live run: nothing is merged by the script
  4. Write requirements with the BA agent: $ba   (in a cloud session: /af:ba)
  Cloud: see "Run it in the cloud" in the plugin's README.
NEXT
