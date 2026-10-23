---
id: constitution-honest-scope
title: The constitution says what is enforced and whose models it governs
purpose: Principle XIV states that the provider boundary governs the harness's own orchestration, not the models the product being built may call, and the constitution no longer claims guarantees the hooks do not provide (subagents denied all git, every git command prompting).
touches:
  - .logic-loom/memory/constitution.md @both
  - .docs/architecture/model-selection-policy.md @both
adds: []
requires: []
safety: false
done-when:
  - ".logic-loom/memory/constitution.md Principle XIV says it constrains the harness's own orchestration and says nothing about the models your product calls"
  - ".logic-loom/memory/constitution.md no longer says subagents are denied all git or that every git command needs approval"
  - ".docs/architecture/model-selection-policy.md credits the provider boundary to Principle XIV, not Principle VI"
check: constitution-honest-scope.check.sh
project-data: false
---

## What changed and why

The constitution is the file the assistant and your team read to learn the rules,
so it must not promise more than the hooks deliver. Two places did. Principle VI
said every git command needs approval and that subagents are denied all git; in
fact cheap local commands such as commit and add run without a prompt by design,
and subagents may run a short read-only list of git commands. The text now says
what the hooks do, and points at `gate-policy.conf` as the arbiter.

Principle XIV also gains a plain scope line: the provider boundary governs the
harness's own orchestration and workers. It does not restrict which models the
product you are building may call. The model-selection policy page now credits
that boundary to Principle XIV instead of Principle VI.

This is wording only. No hook, verdict or setting changes, so no protection is
added or removed.

## If you customised the constitution

Your constitution is held for this update, and an adapter folds in only the two
corrections above and keeps the rest of your text. Check that the Principle VI
and Principle XIV wording reads true for your project.

## What a stock file looks like after

Principle XIV contains the sentence about the harness's own orchestration, the
Principle VI text lists the allowlisted read-only subagent git instead of "denies
all git", and the model-selection policy header names Principle XIV for the
provider boundary.
