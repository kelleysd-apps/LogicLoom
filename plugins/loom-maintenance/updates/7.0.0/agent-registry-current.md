---
id: agent-registry-current
title: Agent lists and AGENTS.md match the agents that load
purpose: AGENTS.md, the agent registry JSON and the agents context page list every loadable agent with its real path, including advisor, checker, reviewer and the two updater agents, and AGENTS.md carries the Escalation Disposition beside the Cross-Check Disposition.
touches:
  - AGENTS.md @both
  - .docs/agents/agent-registry.json @both
  - .claude/context/agents.md @both
adds: []
requires:
  - agents-project-scope
  - escalation-ladder-policy
  - engine-arrival
safety: false
done-when:
  - "every file path in .docs/agents/agent-registry.json exists, and none points under plugins/*/agents/ except constitutional-governance-agent"
  - "the registry has an entry for every agent file in .claude/agents/"
  - "AGENTS.md (.logic-loom/AGENTS.md in an adopted project) names each shipped agent in .claude/agents/"
  - "AGENTS.md carries the Escalation Disposition paragraph"
  - ".claude/context/agents.md lists every project agent that lives under .claude/agents/"
check: agent-registry-current.check.sh
project-data: false
---

## What changed and why

Three lists told the assistant which agents exist: `AGENTS.md`, the agent registry
`.docs/agents/agent-registry.json` and the context page `.claude/context/agents.md`.
They had drifted from what actually loads: five agents were listed at plugin paths
Claude Code never reads, and the advisor, checker, reviewer and the two `/update-loom`
agents were missing. The lists now name every agent under `.claude/agents/` with its
real path.

`AGENTS.md` also gains the Escalation Disposition paragraph next to the existing
Cross-Check Disposition, so a host that reads only `AGENTS.md` still learns how much
checking a change deserves.

## Adopted projects

In an adopted project this file is installed as `.logic-loom/AGENTS.md`; the update
edits that copy and leaves any `AGENTS.md` of your own at the repo root alone.

## What a stock file looks like after

The registry has a `file` for each entry that resolves to a real file, `AGENTS.md`
mentions every shipped agent by name and carries both disposition paragraphs, and
the context page lists the project agents under `.claude/agents/`.
