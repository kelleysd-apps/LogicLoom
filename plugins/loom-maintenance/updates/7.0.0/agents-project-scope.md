---
id: agents-project-scope
title: Five agents moved to .claude/agents so they actually load
purpose: The prd-specialist, subagent-architect, team-synthesizer, framework-sync-agent and memory-context-agent agents live under .claude/agents where Claude Code loads them, no plugin manifest lists an agent file, and the compliance check points authors at .claude/agents instead of plugins/*/agents.
touches:
  - plugins/loom-creation/.claude-plugin/plugin.json @both
  - plugins/loom-memory/.claude-plugin/plugin.json @both
  - plugins/loom-orchestrator/.claude-plugin/plugin.json @both
  - plugins/loom-creation/commands/create-agent.md @both
  - .logic-loom/scripts/bash/constitutional-check.sh @both
  - tests/contract/plugins/test_swarm_lifecycle.sh @template
  - tests/contract/test_spec006_integration.sh @template
adds:
  - .claude/agents/prd-specialist.md @both
  - .claude/agents/subagent-architect.md @both
  - .claude/agents/team-synthesizer.md @both
  - .claude/agents/framework-sync-agent.md @both
  - .claude/agents/memory-context-agent.md @both
removes:
  - plugins/loom-creation/agents/prd-specialist.md @both
  - plugins/loom-creation/agents/subagent-architect.md @both
  - plugins/loom-maintenance/agents/framework-sync-agent.md @both
  - plugins/loom-memory/agents/memory-context-agent.md @both
  - plugins/loom-orchestrator/agents/team-synthesizer.md @both
requires:
  - engine-arrival
safety: false
done-when:
  - ".claude/agents/ holds all five agents, each with a name: line equal to its file name"
  - "none of the five old plugins/*/agents/ files remains"
  - "no plugin.json in loom-creation, loom-memory or loom-orchestrator lists one of the five agents"
  - ".logic-loom/scripts/bash/constitutional-check.sh no longer tells authors to put agents in plugins/*/agents/"
check: agents-project-scope.check.sh
project-data: false
---

## What changed and why

Claude Code reads agents from `.claude/agents/`. Five of LogicLoom's agents
(prd-specialist, subagent-architect, team-synthesizer, framework-sync-agent and
memory-context-agent) were kept under `plugins/*/agents/`, a place Claude Code
never reads here, so they could not be dispatched by name. They now live in
`.claude/agents/`, the three plugin manifests that listed them no longer do, and
the compliance check that used to push authors toward `plugins/*/agents/` now
points at `.claude/agents/`. `/create-agent` writes there too.

## If you edited one of these agents

The old file and the new file are different paths, so the update cannot carry
your edits across by itself. Your version stays in the pre-update tag and in the
saved copy under the update's `mine/` folder. Open it and port your changes into
the new file under `.claude/agents/`.

## What a stock file looks like after

`.claude/agents/<name>.md` exists for each of the five with `name: <name>` in its
frontmatter, the old `plugins/*/agents/` copies are gone, and the only agent left
under a plugin is `constitutional-governance-agent`.
