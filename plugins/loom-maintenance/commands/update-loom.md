---
name: update-loom
description: Bring this project up to date with the latest LogicLoom as a short list of named improvements, adapted around your own changes, as one commit you can undo.
model: opus
---

# /update-loom Command

**SKILL ACTIVATION**: Activate the update-loom skill at
`plugins/loom-maintenance/skills/update-loom/SKILL.md` and follow it step by step.

Updates arrive as named improvements, each with one plain sentence on what it does
for you. A file you never changed takes the new version; a file you did change is
fitted around your edits and you see the result before anything lands. Everything
lands as one commit on your current branch, and `/update-loom undo` reverses it.

> **Safety invariants (never violate):** the deterministic engine
> (`plugins/loom-maintenance/scripts/update-loom.sh`) does every file and git step;
> the skill only talks to you and types the one visible landing command
> (`git merge --ff-only <staged-sha>`, which the governance gate asks you to approve).
> Nothing is ever pushed — run `/git-push` yourself when you are ready.
> Your product code, `features/`, `specs/` and `.cortex/` are never touched.

## Usage

```
/update-loom            # check for and apply an update
/update-loom undo       # reverse the newest update (or name an update id)
/update-loom revisit    # re-ask about improvements you skipped earlier
```

Coming from `/update-framework` on a 6.x copy? Run that command once; if the new
updater has fully arrived it tells you to switch to this one.
