---
id: backlog-dashboard
title: A backlog dashboard ships and refreshes itself at session start
purpose: artifacts/ ships as a folder, one new SessionStart hook in .claude/settings.json regenerates the backlog dashboard from todos.md and backlog.md without git or network, every hook you already had stays, and the repo key in project.conf is the one place the dashboard's issues panel learns which GitHub repository to show.
touches:
  - .claude/settings.json @both
  - .logic-loom/config/project.conf @both
  - .logic-loom/scripts/bash/build-backlog-dashboard.sh @both
  - .logic-loom/scripts/bash/build-backlog-index.sh @both
  - tests/contract/test_backlog_dashboard.sh @template
  - tests/contract/test_adopt_payload_manifest.sh @template
  - tests/contract/test_generated_artifacts_declared.sh @template
adds:
  - .logic-loom/scripts/bash/regenerate-backlog-dashboard.sh @both
  - artifacts/.gitkeep @both
  - artifacts/README.md @both
removes: []
requires: []
safety: true
done-when:
  - ".claude/settings.json has a SessionStart hook whose command runs .logic-loom/scripts/bash/regenerate-backlog-dashboard.sh"
  - ".logic-loom/scripts/bash/regenerate-backlog-dashboard.sh exists, parses, and runs no git and no network command"
  - "the two generators it calls, build-backlog-index.sh and build-backlog-dashboard.sh, exist"
  - "the SessionStart hooks LogicLoom shipped before (worktree-port-namespace.sh and check-dev-branch-base.sh --event SessionStart) are still wired"
check: backlog-dashboard.check.sh
project-data: false
---

## What changed and why

LogicLoom keeps your work list in `.logic-loom/memory/todos.md` and
`.logic-loom/memory/backlog.md`. Two generators,
`build-backlog-index.sh` and `build-backlog-dashboard.sh`, turn them into one
HTML page under `artifacts/`. Until now you had to remember to run them.

This update adds one hook to `.claude/settings.json`: at the start of every
session, `bash .logic-loom/scripts/bash/regenerate-backlog-dashboard.sh` runs
both generators and writes the page only if its content actually changed, so an
unchanged backlog leaves your tree clean. It runs no git and touches no network;
when `jq` or either generator is missing it does nothing and exits 0, so it can
never block a session. `artifacts/` now ships as a folder with a README that says
what belongs there.

The dashboard can also show open GitHub issues. Which repository it reads comes
from one place, the `repo` key in `.logic-loom/config/project.conf`
(`repo = <owner>/<repo>`). Leave it commented out and the issues panel stays
empty. That key is your own setting: the check below does not look at it.

**Why this is a safety note.** It changes the hooks in `.claude/settings.json`,
which decide what runs on your machine. The change is exactly one added
`SessionStart` command with a 15-second timeout. No permission, matcher or other
hook event changes, and every hook already in your file, LogicLoom's or your own,
is kept exactly as it is: the security invariants refuse any version of the file
that drops one. Because it is a safety note it cannot be declined.

## If you customised .claude/settings.json or project.conf

Both are held when you changed them. `.claude/settings.json` gains only the one
`SessionStart` entry beside your hooks; nothing of yours is reordered or
removed. In `project.conf` your project identity is kept; set `repo` yourself if
you want the issues panel.

## What a stock file looks like after

`.claude/settings.json` `hooks.SessionStart` runs three commands:
`worktree-port-namespace.sh`, `check-dev-branch-base.sh --event SessionStart` and
the new `regenerate-backlog-dashboard.sh`. `artifacts/README.md` and
`artifacts/.gitkeep` exist.
