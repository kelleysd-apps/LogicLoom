#!/bin/sh
# Check for note agent-registry-current: every file in .docs/agents/agent-registry.json
# exists and none points at an unloadable plugins/*/agents path, AGENTS.md (or
# .logic-loom/AGENTS.md when adopted) names every shipped agent and carries the Escalation
# Disposition, and .claude/context/agents.md lists the project agents.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Exit 0 = holds.
set -u

root=${REPO_ROOT:-.}
tools=${UPDATE_TOOLS:-$root/plugins/loom-maintenance/scripts}
bad=

reg="$root/.docs/agents/agent-registry.json"
if [ -f "$reg" ]; then
  files=$(sh "$tools/json-flat.sh" "$reg" 2>/dev/null | awk -F '\t' '$1 ~ "^/agents/[^/]+/file$" { print $2 }')
  for f in $files; do
    [ -n "$f" ] || continue
    if [ ! -f "$root/$f" ]; then bad="$bad .docs/agents/agent-registry.json($f-missing)"; continue; fi
    case $f in
      plugins/*/agents/*)
        case $f in
          plugins/loom-governance/agents/constitutional-governance-agent.md) :;;
          *) bad="$bad .docs/agents/agent-registry.json($f-never-loads)";;
        esac;;
    esac
  done
fi

# Every project agent that loads must have a registry entry (skip an agent file absent in an adopted tree).
if [ -f "$reg" ]; then
  regfiles=$(sh "$tools/json-flat.sh" "$reg" 2>/dev/null | awk -F '\t' '$1 ~ "^/agents/[^/]+/file$" { print $2 }')
  for af in "$root"/.claude/agents/*.md; do
    [ -f "$af" ] || continue
    an=$(basename "$af" .md)
    printf '%s\n' "$regfiles" | grep -q -x -F ".claude/agents/$an.md" || bad="$bad .docs/agents/agent-registry.json(no-$an)"
  done
fi

ag="$root/AGENTS.md"
[ -f "$ag" ] || ag="$root/.logic-loom/AGENTS.md"
if [ -f "$ag" ]; then
  for n in advisor checker reviewer deep-reasoner fast-worker prd-specialist subagent-architect team-synthesizer framework-sync-agent memory-context-agent update-adapter update-reviewer; do
    [ -f "$root/.claude/agents/$n.md" ] || continue
    grep -q -F "$n" "$ag" || bad="$bad AGENTS.md(no-$n)"
  done
  grep -q -F 'Escalation Disposition' "$ag" || bad="$bad AGENTS.md(no-Escalation-Disposition)"
fi

cx="$root/.claude/context/agents.md"
if [ -f "$cx" ]; then
  for af in "$root"/.claude/agents/*.md; do
    [ -f "$af" ] || continue
    n=$(basename "$af" .md)
    grep -q -F "$n" "$cx" || bad="$bad .claude/context/agents.md(no-$n)"
  done
fi

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=The agent lists do not match the agents that load:%s; take this update and AGENTS.md, the registry and the context page agree.\n' "$bad"
exit 1
