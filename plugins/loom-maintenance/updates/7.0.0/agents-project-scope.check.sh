#!/bin/sh
# Check for note agents-project-scope: the five agents load from .claude/agents, their
# old plugins/*/agents copies are gone, no plugin.json lists them, and the compliance
# check no longer sends authors to plugins/*/agents.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Exit 0 = holds.
set -u

root=${REPO_ROOT:-.}
tools=${UPDATE_TOOLS:-$root/plugins/loom-maintenance/scripts}
bad=

for n in prd-specialist subagent-architect team-synthesizer framework-sync-agent memory-context-agent; do
  f="$root/.claude/agents/$n.md"
  if [ ! -f "$f" ]; then
    bad="$bad .claude/agents/$n.md"
  elif ! awk -v n="$n" '
      NR == 1 && $0 != "---" { exit 1 }
      NR > 1 && $0 == "---" { exit (ok ? 0 : 1) }
      $0 == "name: " n { ok = 1 }
      END { if (!ok) exit 1 }
    ' "$f"; then
    bad="$bad .claude/agents/$n.md(name)"
  fi
done

for old in \
  plugins/loom-creation/agents/prd-specialist.md \
  plugins/loom-creation/agents/subagent-architect.md \
  plugins/loom-maintenance/agents/framework-sync-agent.md \
  plugins/loom-memory/agents/memory-context-agent.md \
  plugins/loom-orchestrator/agents/team-synthesizer.md
do
  if [ -e "$root/$old" ]; then bad="$bad $old(still-present)"; fi
done

for p in loom-creation loom-memory loom-orchestrator; do
  pj="$root/plugins/$p/.claude-plugin/plugin.json"
  [ -f "$pj" ] || continue
  if sh "$tools/json-flat.sh" "$pj" 2>/dev/null | awk -F '\t' '
      $1 ~ "^/agents/" && $2 ~ /^(prd-specialist|subagent-architect|team-synthesizer|framework-sync-agent|memory-context-agent)$/ { found = 1 }
      END { exit (found ? 0 : 1) }
    '; then
    bad="$bad plugins/$p/.claude-plugin/plugin.json(lists-agent)"
  fi
done

cc="$root/.logic-loom/scripts/bash/constitutional-check.sh"
if [ -f "$cc" ] && grep -F -q 'Create specialized agents in plugins/*/agents/' "$cc"; then
  bad="$bad .logic-loom/scripts/bash/constitutional-check.sh(old-advice)"
fi

ca="$root/plugins/loom-creation/commands/create-agent.md"
if [ -f "$ca" ] && ! grep -F -q '.claude/agents/' "$ca"; then
  bad="$bad plugins/loom-creation/commands/create-agent.md(no-.claude/agents)"
fi

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=These agents still sit where Claude Code never loads them or are listed wrongly:%s; take this update and they move to .claude/agents.\n' "$bad"
exit 1
