---
id: ci-templates-init-parity
title: CI gate templates and /initialize-project parity for adopters
purpose: Three CI gates ship as templates under .logic-loom/templates/workflows/ that /initialize-project offers without ever writing to .github/, with steps for the .brain/ scaffold and the dashboard, and a guide that explains the release loop in prose.
touches:
  - plugins/loom-maintenance/commands/initialize-project.md @both
  - plugins/loom-maintenance/skills/project-initialization/SKILL.md @both
  - tests/contract/test_adopt_entrypoints.sh @template
  - tests/contract/test_promotion_lifecycle.sh @template
adds:
  - .logic-loom/templates/workflows/branch-topology-guard.yml.template @both
  - .logic-loom/templates/workflows/leak-guard.yml.template @both
  - .logic-loom/templates/workflows/plugin-tests.yml.template @both
  - .docs/guides/release-loop-methodology.md @both
requires: []
safety: false
done-when:
  - ".logic-loom/templates/workflows/ holds branch-topology-guard.yml.template, leak-guard.yml.template and plugin-tests.yml.template, none of which names dev-main, sdd-sync-ref, kelleysd-apps or promote-to-main"
  - ".docs/guides/release-loop-methodology.md exists"
  - "plugins/loom-maintenance/commands/initialize-project.md Step 4f offers the templates and says to write nothing to .github/ when you decline"
  - "initialize-project.md has Steps 4g (.brain/) and 4h (dashboard), and the project-initialization skill points at Steps 4f, 4g and 4h"
check: ci-templates-init-parity.check.sh
project-data: false
---

## What changed and why

When a repository adopts LogicLoom, the package never installs `.github/`, so a
project could finish `/initialize-project` with none of the CI gates the framework
itself relies on, and no explanation of why they exist. The old Step 4f only said
which maintainer workflows to delete, which does not apply to your repo because
nothing under your `.github/` came from LogicLoom.

This update adds three workflow templates (a test-suite runner, a content leak
guard, and a branch-provenance guard) and a short guide to the release-line pattern
they come from. `/initialize-project` now offers them one at a time, with the
placeholders spelled out, and writes an adapted copy to `.github/workflows/` only
after you say yes. If you decline, it writes nothing there. The same command also
gains steps to scaffold the `.brain/` knowledge folder and to build the first
backlog dashboard, and the project-initialization skill points at those steps.

Nothing runs by itself: the templates sit under `.logic-loom/templates/` until you
choose to install one.

## If you changed these files

The command and the skill are LogicLoom's. If you edited either, the update holds
it and an adapter keeps your changes and adds Steps 4f to 4h. The templates and the
guide are new files, so they are added unless you already have a file at that path.

## What a stock file looks like after

`initialize-project.md` has a "Step 4f" with an ADOPTED branch that asks once
whether you want to see the CI templates and ends "write nothing to `.github/`", plus
Steps 4g and 4h. `SKILL.md` refers to `initialize-project.md` Steps 4f, 4g and 4h.
Each template opens with a header comment listing what it assumes and its
placeholders.
