---
id: update-framework-handover
title: /update-framework hands over to /update-loom and knows which copy it is in
purpose: An older copy running /update-framework is told to accept the updater bundle first and switch to /update-loom; the old procedure stays whole until the bundle proves it arrived, it detects an adopted install instead of assuming a template clone, and the docs give manual repair steps for a missing or broken update pointer.
touches:
  - plugins/loom-maintenance/commands/update-framework.md @both
  - plugins/loom-maintenance/skills/framework-updater/SKILL.md @both
  - plugins/loom-maintenance/scripts/extract-proposals.sh @both
  - .docs/guides/FRAMEWORK_SYNC_GUIDE.md @both
  - KNOWN_ISSUES.md @template
  - START_HERE.md @template
  - tests/contract/test_update_framework_adopted.sh @template
adds: []
requires:
  - engine-arrival
safety: false
done-when:
  - "plugins/loom-maintenance/commands/update-framework.md opens with a handover section, before its first step, that names update-loom.sh --status and bundle=complete"
  - "update-framework.md still carries the whole old procedure, including the step that advances .sdd-sync-ref"
  - "plugins/loom-maintenance/scripts/extract-proposals.sh defines detect_adopt_mode and parses"
  - "KNOWN_ISSUES.md, where present, names npx logicloom@7 update-bootstrap as the way back from a missing or broken update pointer"
check: update-framework-handover.check.sh
project-data: false
---

## What changed and why

If your copy is still on the older updater, `/update-framework` now starts by
asking one question: has the new updater fully arrived? It runs a read-only
status command. If the answer is yes it tells you to stop and run `/update-loom`.
If part of it is missing it names exactly which files to accept, or points at
`npx logicloom@7 update-bootstrap`. If the status command does not exist yet it
carries on with the old procedure and tells you to accept the updater bundle
first; everything else can then come through `/update-loom`.

The old procedure is kept whole on purpose. Accepting only some of the offered
files must never leave you without any working updater, so the old flow only
steps aside once the new one has proved it is complete.

The same update also makes the old updater notice whether your copy is a template
clone or an install added into an existing project (it no longer assumes a
template clone and offers files you never had), and it rewrites the repair
steps in `KNOWN_ISSUES.md` so a missing or broken update pointer has a written
way out as well as the installer shortcut.

## What a stock file looks like after

`update-framework.md` has a section headed "Handover to `/update-loom`" above
Step 0, mentioning `update-loom.sh --status` and `bundle=complete`, and Steps 0
to 7 below it unchanged in substance, ending with the step that writes
`.sdd-sync-ref`. `extract-proposals.sh` defines `detect_adopt_mode`.
`KNOWN_ISSUES.md` names `npx logicloom@7 update-bootstrap`.
