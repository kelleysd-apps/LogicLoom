---
id: retired-plugins-domain-briefs
title: Seven domain plugins became briefs
purpose: Nothing routes through the seven retired domain-specialist plugin directories; their guidance now lives in plugins/loom-governance/domain-briefs/<domain>.md and is injected by get_domain_brief.
touches:
  - .logic-loom/config/retired-plugins.txt @both
removes:
  - plugins/sdd-domain-backend @both
  - plugins/sdd-domain-database @both
  - plugins/sdd-domain-devops @both
  - plugins/sdd-domain-frontend @both
  - plugins/sdd-domain-performance @both
  - plugins/sdd-domain-security @both
  - plugins/sdd-domain-testing @both
adds: []
requires: []
safety: false
done-when:
  - "no hook command in .claude/settings.json names a path under any of the seven directories"
  - "no .claude/commands/*.md bridge stub points at any of them"
  - ".mcp.json names no server under them"
  - "each of the seven briefs exists under plugins/loom-governance/domain-briefs/"
  - ".logic-loom/config/retired-plugins.txt lists all seven names"
check: retired-plugins-domain-briefs.check.sh
project-data: false
---

## What changed and why

The seven domain-specialist plugins were folded into one registry of short briefs
that the governance plugin injects into workers on demand. A copy of an old
directory may still sit under `plugins/`. LogicLoom never deletes it: it may carry
edits of yours. If nothing is wired to it, keeping it is harmless. This update
records the old names in one list so the harness checks skip those directories.

| Old plugin | Replaced by |
|---|---|
| sdd-domain-backend | plugins/loom-governance/domain-briefs/backend.md |
| sdd-domain-database | plugins/loom-governance/domain-briefs/database.md |
| sdd-domain-devops | plugins/loom-governance/domain-briefs/devops.md |
| sdd-domain-frontend | plugins/loom-governance/domain-briefs/frontend.md |
| sdd-domain-performance | plugins/loom-governance/domain-briefs/performance.md |
| sdd-domain-security | plugins/loom-governance/domain-briefs/security.md |
| sdd-domain-testing | plugins/loom-governance/domain-briefs/testing.md |

To remove one yourself: `git rm -r plugins/<old name>`.

## What a stock file looks like after

`.logic-loom/config/retired-plugins.txt` lists the seven old names, one per line,
and the seven briefs exist. Nothing else changes unless you remove a directory
yourself.
