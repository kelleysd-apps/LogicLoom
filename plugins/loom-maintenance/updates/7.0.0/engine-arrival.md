---
id: engine-arrival
title: Updates arrive as named improvements you approve and can undo
purpose: The /update-loom engine, its tools, skill, command, bridge stub, the two read-only agents, the channel map and the notes bundle are present and complete, so this copy can take later LogicLoom changes as purpose-based notes in one undoable commit.
touches:
  - .claude/commands/.bridge-manifest.json @both
  - plugins/loom-maintenance/.claude-plugin/plugin.json @both
  - README.md @template
  - plugins/loom-maintenance/README.md @both
adds:
  - plugins/loom-maintenance/scripts/update-loom.sh @both
  - plugins/loom-maintenance/scripts/update-loom-common.sh @both
  - plugins/loom-maintenance/scripts/json-flat.sh @both
  - plugins/loom-maintenance/scripts/json-valid.sh @both
  - plugins/loom-maintenance/scripts/security-invariants.sh @both
  - plugins/loom-maintenance/scripts/updates-lint.sh @both
  - plugins/loom-maintenance/scripts/updates-checks.sh @both
  - plugins/loom-maintenance/skills/update-loom/SKILL.md @both
  - plugins/loom-maintenance/commands/update-loom.md @both
  - .claude/commands/update-loom.md @both
  - .claude/agents/update-adapter.md @both
  - .claude/agents/update-reviewer.md @both
  - .logic-loom/config/update-channels.conf @both
  - plugins/loom-maintenance/updates/README.md @both
  - plugins/loom-maintenance/updates/BUNDLE.sha256 @both
requires: []
safety: false
done-when:
  - "every row of plugins/loom-maintenance/updates/BUNDLE.sha256 names a file that is present and whose sha256 matches, and the rows include the engine, its common library, the JSON tools, the invariants script, the linter, the checks runner, the skill, the command and its stub, the two agents, the retired-plugin list and the channel map"
  - ".claude/commands/.bridge-manifest.json maps update-loom to plugins/loom-maintenance/commands/update-loom.md, and plugins/loom-maintenance/.claude-plugin/plugin.json lists update-loom under both commands and skills"
  - ".claude/agents/update-adapter.md and .claude/agents/update-reviewer.md declare exactly the tools Read, Grep and Glob and no tool that can write or run commands"
check: engine-arrival.check.sh
project-data: false
---

## What changed and why

Until now an update meant reading a long list of changed files and deciding on
each one. From this release your copy can take changes as short, named
improvements instead: each says in one sentence what it is for, is checked
against your copy, is adapted around anything you changed yourself, and lands as
one commit you can undo.

This improvement is the machinery that makes that possible, and it is why you
may already have it: the old `/update-framework` asked you to accept these files
first. It brings the `/update-loom` command and skill, the scripts that plan,
check and apply an update, the two read-only helper agents (one adapts a file
you changed, one reviews the plan; neither can write anything), the map of which
folders are LogicLoom's and which are yours, and a manifest of hashes
(`BUNDLE.sha256`) so a missing or half-copied piece is reported by name instead
of failing halfway through.

Nothing of yours is touched. If every piece is already here, the update records
this improvement as acknowledged and goes on to the next one.

## What a stock file looks like after

`plugins/loom-maintenance/updates/BUNDLE.sha256` has one `<hash>  <path>` line per
updater file and every hash matches the file on disk. `update-loom` appears in
`.claude/commands/.bridge-manifest.json` and under both `commands` and `skills`
in the `loom-maintenance` plugin manifest. The two agent files list `Read`,
`Grep` and `Glob` as their tools and nothing else.
