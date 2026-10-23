---
id: shipped-docs-honest
title: Shipped docs and scripts say things that are true in your repo
purpose: No shipped document tells you to open a doc your copy does not have, the scripts print next steps that name files you do have, and the stale counts and dead citations are gone.
touches:
  - .docs/agents/shared/task-handoffs/README.md @both
  - .docs/agents/shared/task-handoffs/context-transfers.md @both
  - .docs/architecture/freeze-scope-protocol.md @both
  - .docs/architecture/evaluator-protocol.md @both
  - .docs/policies/code-review-policy.md @both
  - .docs/policies/environment-promotion-policy.md @both
  - .docs/policies/shell-idiom-policy.md @both
  - .docs/policies/todo-architecture-policy.md @both
  - .logic-loom/adapters/HOSTS.md @both
  - .logic-loom/adapters/README.md @both
  - .logic-loom/adapters/install.sh @both
  - .logic-loom/memory/constitution_update_checklist.md @both
  - .logic-loom/scripts/bash/check-gh-telemetry.sh @both
  - .logic-loom/config/architecture.conf @both
  - features/README.md @both
  - plugins/CONTRIBUTING.md @both
  - plugins/MANIFEST-SCHEMA.md @both
  - plugins/TESTING.md @both
  - plugins/loom-creation/skills/create-plugin/SKILL.md @both
  - plugins/loom-governance/skills/governance-preflight/SKILL.md @both
  - tests/contract/test_shipped_path_references.sh @template
  - .logic-loom/templates/amendments-template.md @both
  - .logic-loom/templates/environment-promotion/check-branch-base.sh.tmpl @both
  - .logic-loom/templates/environment-promotion/deploy-seam.sh.tmpl @both
adds: []
requires: []
safety: false
done-when:
  - "none of the touched documents cites a .md file under .docs/governance, .docs/design, .docs/reports, .docs/memory or START_HERE.md, which your copy does not carry"
  - ".logic-loom/adapters/install.sh tells you to check core.hooksPath and the pre-push hook, and does not give a tests/contract path as the way to verify enforcement"
  - ".logic-loom/scripts/bash/check-gh-telemetry.sh prints no pointer to START_HERE.md"
  - ".logic-loom/config/architecture.conf sets no TOTAL_AGENT_COUNT"
  - "plugins/CONTRIBUTING.md points at the improvement notes under plugins/loom-maintenance/updates/ as the way to ship a change, and no touched document points at the retired .docs/guides/MIGRATION_GUIDE.md"
  - ".logic-loom/templates/amendments-template.md, check-branch-base.sh.tmpl and deploy-seam.sh.tmpl no longer say that /update-framework will not touch your copy"
check: shipped-docs-honest.check.sh
project-data: false
---

## What changed and why

A document can be true in the LogicLoom repository and false in yours. LogicLoom
keeps some guides, reports and tests that it does not send to your repository, so
a sentence such as "see START_HERE.md" or "verify with
tests/contract/test_git_adapter.sh" sent you to a file you do not have, usually at
the moment you were deciding whether something worked.

This update edits twenty files so they say only things that hold in your copy. The
install script for the git adapter now prints two commands you can run
(`git config --get core.hooksPath` and a test for the pre-push hook) instead of a
test file that is not there. The GitHub telemetry notice says what the setting does
in one sentence instead of pointing at a missing guide. The stale agent, plugin and
command counts are removed from `architecture.conf`, because nothing reads them and
they had drifted. Citations of documents LogicLoom does not ship, and of the retired
migration guide, are rewritten or dropped. `plugins/CONTRIBUTING.md` now describes
how a change is shipped as an improvement note.

Three scaffolds that you copy and then own (`amendments-template.md`,
`check-branch-base.sh.tmpl` and `deploy-seam.sh.tmpl`) used to say that
`/update-framework` will not touch your copy. The updater is now `/update-loom`, which
never overwrites your copy either but may offer a reviewed change you approve; the
three now say exactly that.

Every edit is wording. No hook, verdict or setting changes, so no protection is added
or removed.

## If you changed these files

These are documentation and a few messages in scripts. If you edited one, the update
holds it and an adapter folds the corrections in around your edits. If you removed a
whole document on purpose, nothing is added back.

## What a stock file looks like after

The twenty files read as they do in the current LogicLoom release: no link to a
document outside your copy, `install.sh` ending with the `core.hooksPath` and pre-push
checks plus one line saying the full conformance suite lives only in the LogicLoom
repository, and `architecture.conf` carrying a comment where the count keys used to be.
