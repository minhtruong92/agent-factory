#!/usr/bin/env bash
# Finds the af plugin (the agent pipeline) and runs its runner from this repository. It only locates the plugin and
# holds no logic; written by the plugin's init script. Lookup order:
#   1. $AGENT_PIPELINE_HOME            a checkout or install of the plugin (also the way to pin a version)
#   2. plugins/af                      next to this repository's scripts (the plugin's own repository)
#   3. the plugin installed in the agent CLI of this run (AGENT_CLI, else .agents/config, else claude)
#   4. the plugin installed in the other CLI
set -euo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

claude_plugin() {
  local d p root=${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins
  if command -v jq >/dev/null 2>&1 && [[ -f $root/installed_plugins.json ]]; then
    p=$(jq -r '[(.plugins // {}) | to_entries[] | select(.key | startswith("af@")) | .value[] | .installPath] | last // empty' \
          "$root/installed_plugins.json" 2>/dev/null || true)
    if [[ -n $p && -f $p/scripts/run.sh ]]; then echo "$p"; return 0; fi
  fi
  d=$(ls -d "$root"/cache/*/af/*/ 2>/dev/null | sort -V | tail -1 || true)
  if [[ -n $d && -f $d/scripts/run.sh ]]; then echo "${d%/}"; return 0; fi
  # a plugin turned on in the claude.ai account (this is how a cloud session gets it)
  # An updated plugin is synced into af~g<generation> instead of af: take the highest generation.
  d=$(for p in "$root"/synced/*/af/ "$root"/synced/*/af~g*/; do
        [[ -f ${p}scripts/run.sh ]] || continue
        g=${p%/}; g=${g##*/af}; g=${g#?g}
        printf '%s\t%s\n' "${g:-1}" "${p%/}"
      done | sort -n | tail -1 | cut -f2)
  if [[ -n $d ]]; then echo "$d"; return 0; fi
  return 1
}

copilot_plugin() {
  local found p d
  command -v copilot >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 1
  found=$(copilot plugin list --json 2>/dev/null </dev/null \
        | jq -r '[.[] | select(.name == "af")] | first // empty | "\(.marketplace // "")\t\(.rootPath // "")"' 2>/dev/null || true)
  [[ -n $found ]] || return 1
  # A plugin added from a local folder is listed with its path. One installed from GitHub is not: it is kept under
  # <Copilot home>/installed-plugins/<marketplace>/<name>.
  p=${found#*$'\t'}; d=${found%%$'\t'*}
  [[ -n $p ]] || p=${COPILOT_HOME:-$HOME/.copilot}/installed-plugins/${d:-_direct}/af
  if [[ -f $p/scripts/run.sh ]]; then echo "$p"; return 0; fi
  return 1
}

find_plugin() {
  local d cli=${AGENT_CLI:-}
  for d in "${AGENT_PIPELINE_HOME:-}" "$HERE/../../plugins/af"; do
    if [[ -n $d && -f $d/scripts/run.sh ]]; then (cd "$d" && pwd); return 0; fi
  done
  if [[ -z $cli && -f $HERE/../../.agents/config ]]; then
    cli=$(sed -n "s/^AGENT_CLI=[\"']\{0,1\}\([a-z]*\).*/\1/p" "$HERE/../../.agents/config" | tail -1)
  fi
  if [[ $cli == copilot ]]; then copilot_plugin || claude_plugin; else claude_plugin || copilot_plugin; fi
}

PLUGIN=$(find_plugin) || {
  echo "The af plugin was not found. Install it:  claude plugin install af@agent-factory" >&2
  echo "(Claude Code cloud: add it at claude.ai/customize/plugins, then start a new session)" >&2
  echo "(GitHub Copilot CLI: copilot plugin install af@agent-factory)" >&2
  echo "or point AGENT_PIPELINE_HOME at a copy of it." >&2
  exit 2
}
export PIPELINE_CMD="scripts/agents/run.sh"
exec bash "$PLUGIN/scripts/run.sh" "$@"
