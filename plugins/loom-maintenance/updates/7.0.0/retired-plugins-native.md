---
id: retired-plugins-native
title: Plugins replaced by Claude Code's own features
purpose: Nothing routes through sdd-dev-loop, loom-dev-loop, sdd-debug or sdd-domain-template, which were replaced by native /workflow, /loop and /goal and by /create-plugin.
touches:
  - .logic-loom/config/retired-plugins.txt @both
removes:
  - plugins/sdd-dev-loop @both
  - plugins/loom-dev-loop @both
  - plugins/sdd-debug @both
  - plugins/sdd-domain-template @both
adds: []
requires: []
safety: false
done-when:
  - "no hook command in .claude/settings.json names a path under any of the four directories"
  - "no .claude/commands/*.md bridge stub points at any of them"
  - ".mcp.json names no server under them"
  - ".logic-loom/config/retired-plugins.txt lists all four names"
check: retired-plugins-native.check.sh
project-data: false
---

## What changed and why

These four plugins were removed: sdd-dev-loop and loom-dev-loop were superseded by
Claude Code's native /workflow, /loop and /goal, sdd-domain-template by
/create-plugin, and sdd-debug had no successor. A copy may still hold the
directory. LogicLoom never deletes it: it may carry edits of yours, and nothing in
git can tell your work from a stale copy. If nothing is wired to it, keeping it is
harmless.

| Old plugin | Replaced by |
|---|---|
| sdd-dev-loop | native /workflow, /loop and /goal |
| loom-dev-loop | native /workflow, /loop and /goal |
| sdd-debug | (none) |
| sdd-domain-template | /create-plugin |

To remove one yourself: `git rm -r plugins/<old name>`.

## What a stock file looks like after

`.logic-loom/config/retired-plugins.txt` lists the four names; nothing else changes
unless you remove a directory yourself.
