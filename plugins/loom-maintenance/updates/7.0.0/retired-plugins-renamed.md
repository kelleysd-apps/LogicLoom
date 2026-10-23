---
id: retired-plugins-renamed
title: Seven sdd-* plugins live on under loom-* names
purpose: Nothing in this project routes a hook, command, MCP server or bridge stub through the seven retired sdd-* plugin directories whose work moved to loom-* plugins; any copy left on disk is reported with its successor and the user is told once.
touches:
  - .logic-loom/config/retired-plugins.txt @both
removes:
  - plugins/sdd-creation @both
  - plugins/sdd-git @both
  - plugins/sdd-maintenance @both
  - plugins/sdd-memory @both
  - plugins/sdd-orchestrator @both
  - plugins/sdd-orchestrator-hook @both
  - plugins/sdd-governance @both
adds: []
requires: []
safety: false
done-when:
  - "no hook command in .claude/settings.json names a path under any of the seven directories"
  - "no .claude/commands/*.md bridge stub points at any of them"
  - ".mcp.json names no server under them"
  - ".logic-loom/config/retired-plugins.txt lists all seven names"
check: retired-plugins-renamed.check.sh
project-data: false
---

## What changed and why

Seven plugins were renamed from `sdd-*` to `loom-*` and their work moved with
them. A copy of an old directory may still sit under `plugins/`. LogicLoom never
deletes it: it may carry edits of yours, and git cannot tell your work from a stale
copy. If nothing is wired to it, keeping it is harmless. This update records the
old names in one list so the harness checks skip those directories, and tells you
which ones are on disk and what replaced them.

| Old plugin | Replaced by |
|---|---|
| sdd-creation | loom-creation |
| sdd-git | loom-git |
| sdd-maintenance | loom-maintenance |
| sdd-memory | loom-memory |
| sdd-orchestrator | loom-orchestrator |
| sdd-orchestrator-hook | loom-orchestrator-hook |
| sdd-governance | loom-governance |

To remove one yourself: `git rm -r plugins/<old name>`.

## What a stock file looks like after

`.logic-loom/config/retired-plugins.txt` lists the seven old names, one per line.
Nothing else changes unless you remove a directory yourself.
