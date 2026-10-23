---
id: retired-components
title: Retired MCP server and leftover scaffolding
purpose: Nothing references the sdd-marketplace MCP server (.mcp.json entry), src/sdd/__init__.py, .specify/config/refinement.conf, plugins/migrate-to-plugins.sh or plugins/create-domain-plugin.sh.
touches:
  - .logic-loom/config/retired-plugins.txt @both
removes:
  - src/sdd/__init__.py @template
  - .specify/config/refinement.conf @template
  - plugins/migrate-to-plugins.sh @both
  - plugins/create-domain-plugin.sh @both
adds: []
requires: []
safety: false
done-when:
  - ".mcp.json names no sdd-marketplace server"
  - "no hook command in .claude/settings.json and no .claude/commands/*.md stub names any of the listed files"
check: retired-components.check.sh
project-data: false
---

## What changed and why

Four leftover files and one MCP server were retired. The `sdd-marketplace` server
(an entry in `.mcp.json`, no directory) was replaced by Anthropic's plugin
marketplace and the Docker MCP Toolkit; the two plugin helper scripts and the two
scaffolding files have no successor. A copy may still hold them. LogicLoom never
deletes them: they may carry edits of yours. If nothing points at them, keeping
them is harmless; this update only tells you which are on disk.

| Retired item | Replaced by |
|---|---|
| `sdd-marketplace` entry in .mcp.json | Claude Code plugin marketplace and Docker MCP Toolkit |
| src/sdd/__init__.py | (none) |
| .specify/config/refinement.conf | (none) |
| plugins/migrate-to-plugins.sh | (none) |
| plugins/create-domain-plugin.sh | (none) |

To remove one yourself: `git rm <path>`; for the server, delete its entry from `.mcp.json`.

## What a stock file looks like after

`.mcp.json` has no `sdd-marketplace` server. The listed files are absent unless you
chose to keep them.
