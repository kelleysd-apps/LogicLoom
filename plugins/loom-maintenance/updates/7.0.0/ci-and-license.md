---
id: ci-and-license
title: LogicLoom's own CI runs the new suites; the MIT text ships
purpose: In a template clone the plugin-tests workflow and the local test runner register and run the update-loom suites, and LICENSE carries the MIT text both package.json files declare.
touches:
  - .github/workflows/plugin-tests.yml @template
  - tests/run_all_tests.sh @template
  - .github/workflows/promote-to-main.yml @template
  - .github/workflows/release-tag.yml @template
  - tests/contract/test_release_publication.sh @template
  - tests/contract/test_release_sync_ref.sh @template
adds:
  - LICENSE @template
requires: []
safety: false
done-when:
  - "every update-loom suite under tests/contract (test_update_*.sh, except the network-bound test_update_framework.sh) is registered in both tests/run_all_tests.sh and .github/workflows/plugin-tests.yml, and plugin-tests.yml runs only suites that exist; a suite of your own that is not registered is reported, never failed"
  - "neither plugin-tests.yml nor tests/run_all_tests.sh names test_release_migrations.sh"
  - "LICENSE begins with MIT License"
check: ci-and-license.check.sh
project-data: false
---

## What changed and why

This note applies to a clone of the LogicLoom template. A project that adopted
LogicLoom has no `.github/`, no `tests/` and no root `LICENSE` from us, so for that
copy the check is skipped and nothing is added.

In a template clone, the CI workflow is what stops a broken change from shipping.
It had fallen behind: the new update-loom test suites were not registered, and the
workflow and the runner still named a test of the retired migration machinery. The
`plugin-tests.yml` workflow and the local test runner now register and run the
update-loom suites and drop the retired one. `LICENSE` carries the MIT text that both
`package.json` files already declared.

The two release workflows, `promote-to-main.yml` and `release-tag.yml`, are the
maintainers' own release pipeline, not something a clone needs. They and their two
tests (`test_release_publication.sh`, `test_release_sync_ref.sh`) are listed here only
so the update names every file it carries; the check never looks at them. If you
deleted them (as `/update-framework` and `/update-loom` tell a clone to do), the
update holds each one as yours: choose *Keep mine* and they stay deleted. Deleting
the two tests along with the workflows is the matching choice.

## If you changed these files

`plugin-tests.yml` and the runner are LogicLoom's. If you edited one, the update holds
it and an adapter keeps your edits and folds in the new suites. A test suite you added
under `tests/contract/` that is not listed in `plugin-tests.yml` is yours: the check
reports it as a warning and does not fail.

## What a stock file looks like after

`plugin-tests.yml` has a step for each suite, including
`sh tests/contract/test_update_loom.sh` and `sh tests/contract/test_update_notes.sh`.
`LICENSE` opens with "MIT License".
