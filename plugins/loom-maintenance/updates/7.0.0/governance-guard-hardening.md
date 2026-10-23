---
id: governance-guard-hardening
title: Governance guards close 124 bypasses and an unreadable-payload hole
purpose: protect-governance-files.sh catches the mutating verbs, path spellings and cd/sh -c indirections that used to slip past it, both guards stop treating an unreadable payload as harmless, both stay wired on PreToolUse, and the threat model lists honestly what still passes.
touches:
  - plugins/loom-governance/hooks/scripts/protect-governance-files.sh @both
  - plugins/loom-governance/hooks/scripts/subagent-git-guard.sh @both
  - .docs/architecture/governance-threat-model.md @both
  - tests/contract/test_governance_hooks.sh @template
  - tests/contract/test_environment_scaffolding.sh @template
adds: []
removes:
  - .logic-loom/lib/parallel.sh @both
requires: []
safety: true
done-when:
  - "plugins/loom-governance/hooks/scripts/protect-governance-files.sh exists, parses, treats cp, ln, patch, rsync, tar and unzip as mutators, carries a cd/pushd prefix across segments, unwraps sh -c, and resolves an empty target to deny (subagent) or ask (main agent) when no structured parser is present"
  - "plugins/loom-governance/hooks/scripts/subagent-git-guard.sh exists, parses, and denies a subagent whose command it could not read"
  - "plugins/loom-governance/hooks/scripts/subagent-git-guard.sh carries the update-loom engine allowlist: a subagent that names the engine is denied unless it asks for --status, --detect-base, --plan or --help and for none of the engine's other modes or any --selftest-"
  - ".claude/settings.json runs protect-governance-files.sh on PreToolUse for both the Bash and the Write/Edit matchers, and subagent-git-guard.sh on PreToolUse for Bash"
  - ".docs/architecture/governance-threat-model.md, where present, lists what still passes the guard"
  - "no hook, plugin or framework script sources .logic-loom/lib/parallel.sh while that file is absent"
check: governance-guard-hardening.check.sh
project-data: false
---

## What changed and why

Two hooks stand between the assistant and your governance files and git history.
Both had holes.

`protect-governance-files.sh` decides whether a shell command would change a
protected file (the hooks, `.claude/settings.json`, `governance.conf`,
`gate-policy.conf`, the constitution and the rest). It used to look for the
protected path as plain text in a short list of commands. A probe found 124 ways
past it. It now also treats `cp`, `ln`, `patch`, `rsync`, `tar`, `unzip`, and the
writing forms of `find`, `curl` and `wget` as mutators; resolves `./`, `//` and
`..` spellings of a path before comparing; remembers a `cd` or `pushd` into a
directory for the rest of the command; and looks inside `sh -c "..."`. With
neither `jq` nor `python3` on the machine the hook used to see an empty target
and allow it; now a subagent is denied and the main agent is asked.

`subagent-git-guard.sh` had the same empty-payload hole: a command it could not
read did not look like git, so it passed. A subagent is now denied in that case.
The main agent is unaffected, because `git-safety-gate.sh` gates its git anyway.

The same guard also learns the `/update-loom` engine. The engine runs its own git
inside `update-loom.sh`, where a string gate cannot see it, so for a subagent the
rule is an allowlist rather than a list of banned modes: a Bash command that names
the engine is denied unless it asks for `--status`, `--detect-base`, `--plan` or
`--help`, and for none of the engine's other modes, any `--selftest-` mode,
`--upstream-url` or `--i-am-pointing-at-a-fork`. Those four modes are no-commit,
not read-only: they fetch into a local ref and may heal a crashed stage's leftovers.
A subagent that only wants to read the engine uses the Read and Grep tools.

`.docs/architecture/governance-threat-model.md` gains two entries that say
plainly what still passes, for example `eval`, an interpreter such as
`python3 -c`, a path in a variable, and `find ... -delete`. The guards are a
floor, not a sandbox, and the document now says which forms are still open.

`.logic-loom/lib/parallel.sh` is retired in the same change: nothing in LogicLoom
called it. LogicLoom never deletes a file you may have edited, so if you kept it
it stays; the check only fails if something still sources it after it is gone.

Because this is a safety note it cannot be declined.

## If you customised either hook script

The script is held, and an adapter folds the new handling into your copy while
keeping your own changes. The check then looks for each new mechanism by name in
your script, so an adaptation that drops one fails the check and the update
stops before it lands.

## What a stock file looks like after

`protect-governance-files.sh` has the `cp|ln|patch|rsync` and `tar|unzip`
mutator cases, the `norm_path` and `seg_names_prot` helpers, the `CD_PREFIX`
carry, the `UNWRAP_N` loop and the `undetermined_target` function.
`subagent-git-guard.sh` has a deny branch for an empty `COMMAND` from a
subagent when `have_structured_parser` is false, and the update-loom allowlist
(the engine-name match, the four allowed modes and the `--selftest-` refusal).
`.claude/settings.json` wires both, unchanged from before.
