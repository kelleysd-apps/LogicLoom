---
id: governance-protected-paths
title: The updater and its trust root are protected files
purpose: A subagent cannot rewrite the updater, its notes, its two helper agents, framework-upstream.conf or tool-restrictions.json, and a main-agent edit to any of them asks you first, because each is a protected_paths entry in .logic-loom/config/governance.conf.
touches:
  - .logic-loom/config/governance.conf @both
adds: []
removes: []
requires: []
safety: true
done-when:
  - ".logic-loom/config/governance.conf protects plugins/loom-maintenance/scripts"
  - ".logic-loom/config/governance.conf protects plugins/loom-maintenance/updates"
  - ".logic-loom/config/governance.conf protects .claude/agents/update-adapter.md and .claude/agents/update-reviewer.md"
  - ".logic-loom/config/governance.conf protects .logic-loom/config/framework-upstream.conf"
  - ".logic-loom/config/governance.conf protects .claude/policies/tool-restrictions.json"
  - "the two protected_paths entries LogicLoom shipped before (memory-backend.conf and brain.conf) are still there"
check: governance-protected-paths.check.sh
project-data: false
---

## What changed and why

`/update-loom` changes LogicLoom's own files in your project, so the files that
decide what it does are worth the same protection as the hooks. Six paths are
added to `protected_paths` in `.logic-loom/config/governance.conf`:

| Path | Why it is protected |
|---|---|
| `plugins/loom-maintenance/scripts` | the update engine, its linter, checks runner and security invariants |
| `plugins/loom-maintenance/updates` | the improvement notes and their checks, which decide what is safe to apply |
| `.claude/agents/update-adapter.md` | the agent that adapts a file you changed |
| `.claude/agents/update-reviewer.md` | the agent that reviews every update plan before you see it |
| `.logic-loom/config/framework-upstream.conf` | where updates are fetched from (the trust root) |
| `.claude/policies/tool-restrictions.json` | the dangerous-command and file-operation rules |

With these entries the governance-file guard denies a subagent any edit to them,
and asks you before the main agent edits one. Nothing else changes: this only
adds entries, and `protected_paths` has no syntax that could remove one.

Because this is a safety note it cannot be declined.

## If you customised governance.conf

Your file is held, and only the six lines above are added beside your own. Every
`protected_paths` entry you already have is kept; the security invariants refuse
any version of the file that drops one. An entry of yours that already covers one
of the six (for example `protected_paths = plugins/loom-maintenance`) counts: the
check accepts a parent directory.

## What a stock file looks like after

Below the two shipped entries for `memory-backend.conf` and `brain.conf`,
`governance.conf` has one `protected_paths = <path>` line for each of the six
paths in the table.
