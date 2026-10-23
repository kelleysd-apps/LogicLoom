---
id: git-policy-tokenizer
title: Git approval is decided by the gate's tokenizer, not by regex in tool-restrictions.json
purpose: tool-restrictions.json no longer carries the seven regex git-approval patterns that duplicated and could contradict git-safety-gate.sh; its git_operations section stays present and carries none of them, and git-safety-gate.sh, wired on every Bash call and reading gate-policy.conf, is what decides which git operations ask.
touches:
  - .claude/policies/tool-restrictions.json @both
  - .docs/policies/branching-strategy-policy.md @both
  - tests/contract/test_policy_matching.sh @template
adds: []
removes: []
requires: []
relaxes:
  - .claude/policies/tool-restrictions.json :: pattern@git_operations :: git.*push.*--force
  - .claude/policies/tool-restrictions.json :: pattern@git_operations :: git.*checkout.*-b
  - .claude/policies/tool-restrictions.json :: pattern@git_operations :: git.*commit
  - .claude/policies/tool-restrictions.json :: pattern@git_operations :: git.*push
  - .claude/policies/tool-restrictions.json :: pattern@git_operations :: git.*merge
  - .claude/policies/tool-restrictions.json :: pattern@git_operations :: git.*rebase
  - .claude/policies/tool-restrictions.json :: pattern@git_operations :: git.*branch.*-D
safety: true
done-when:
  - ".claude/policies/tool-restrictions.json parses, still has a git_operations section, and that section lists none of the seven removed patterns (a pattern of your own there is reported as a warning, not a failure)"
  - "none of the seven removed regex patterns remains under git_operations; the same text under another policy, such as a stricter git.*push under dangerous_commands, is untouched and never counts against you"
  - "the two git-shaped rules that were kept are still there: git.*reset.*--hard.*origin/main under dangerous_commands (action block) and the rule against deleting a .git directory under file_operations"
  - ".claude/settings.json runs plugins/loom-governance/hooks/scripts/git-safety-gate.sh on PreToolUse for the Bash matcher, and the script exists"
  - ".logic-loom/config/gate-policy.conf sets git.push = ask and git.history-rewrite = ask, and no line sets either to silent"
  - ".docs/policies/branching-strategy-policy.md no longer claims that every commit raises an approval prompt"
check: git-policy-tokenizer.check.sh
project-data: false
---

## What changed and why

Two things in LogicLoom used to answer the question "is this git command
dangerous enough to ask you first?". One is `git-safety-gate.sh`, which splits a
command into segments, finds `git` at a command position and classifies the
subcommand against `.logic-loom/config/gate-policy.conf`. The other was a list of
seven regular expressions in the `git_operations` section of
`.claude/policies/tool-restrictions.json`. A regex that spans the whole line
cannot tell a command from data, so `git.*commit` fired on a read-only
`git log ... | grep commit`, and `git.*merge` fired on `git merge-base`. The
regex list was a second, weaker copy of a decision the gate already makes.

This update removes those seven patterns from that list. The section itself stays,
with a description saying the gate owns git approval, so anything that walks the
policy file sees the same shape as before.

**This note removes protections from a security file, so you are shown each one.**
The seven patterns removed, verbatim, and what replaces each:

| Removed pattern | Replaced by (gate-policy.conf, read by git-safety-gate.sh) |
|---|---|
| `git.*push.*--force` | `git.push = ask`, a floor entry that cannot be set silent |
| `git.*push` | `git.push = ask`, a floor entry that cannot be set silent |
| `git.*merge` | `git.merge = ask` |
| `git.*rebase` | `git.rebase = ask` |
| `git.*branch.*-D` | `git.branch.write = ask` |
| `git.*checkout.*-b` | `git.branch.write = ask` (it covers `checkout -b` and `switch -c`) |
| `git.*commit` | `git.commit`, shipped `silent` |

History rewriting (`filter-branch`, `update-ref` and the like) is its own floor
entry, `git.history-rewrite = ask`, which the regex list never covered.

Read the last row plainly: after this update a local commit by the main agent
runs without an extra LogicLoom prompt, as `gate-policy.conf` already intended
(it is cheap to undo, and approval is taken at `/git-push`). It is still logged
and still in the transcript. If you want commits to ask, set `git.commit = ask`
in your `gate-policy.conf`; that file, not the regex list, is where this is
decided. A subagent is unaffected: `subagent-git-guard.sh` still denies it every
mutating git command.

Two git-shaped rules are deliberately kept, because they are stricter than the
gate: the hard reset to `origin/main` (blocked outright) and the rule against
recursively deleting a `.git` directory.

`.docs/policies/branching-strategy-policy.md` is corrected to match: it used to
say every commit raises an approval prompt, which was not true.

Because this is a safety note it cannot be declined. When it is offered you are
shown the seven entries above and asked to take it or stop the update.

## If you customised tool-restrictions.json

Your file is held, and only the seven listed patterns are taken out of
`git_operations`. Every other pattern and action of yours stays exactly as it is;
the security invariants refuse any other removal or any `block` turned into
`warn`, and the permission to remove one of the seven applies to the
`git_operations` section only: the same text under another policy (a stricter
`git.*push` in `dangerous_commands`, say) is still protected. If you added git
patterns of your own to `git_operations`, they are kept too, and this note's check
reports them as a warning (it fails only if one of the seven is still there). The
gate is where git approval is decided, so consider moving the rule into
`gate-policy.conf` instead.

## What a stock file looks like after

`policies.git_operations` in `.claude/policies/tool-restrictions.json` has
`"action": "require_approval"` and `"patterns": []` (plus any patterns of your
own). The `dangerous_commands`, `file_operations`, `network_operations` and
`privileged_operations` sections are unchanged. `.claude/settings.json` still runs
`git-safety-gate.sh` on every Bash call, and `gate-policy.conf` still sets
`git.push` and `git.history-rewrite` to `ask`.
