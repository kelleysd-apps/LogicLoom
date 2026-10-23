---
id: retired-plugins-tolerated
title: A retired plugin left on disk no longer turns your checks red
purpose: The manifest validator and the contract suites read the one flat list in retired-plugins.txt and skip a retired plugin directory a copy still holds, instead of failing on its old manifest shape.
touches:
  - .logic-loom/scripts/python/validate-plugin-manifests.py @both
  - .claude/context/skills.md @both
  - tests/contract/test_bash32_floor.sh @template
  - tests/contract/test_model_agnostic.sh @template
  - tests/contract/test_adopt_applier.sh @template
  - tests/contract/test_plugin_manifest_schema.sh @template
  - tests/contract/test_deprecation.sh @template
  - tests/contract/plugins/test_plugin_lifecycle.sh @template
adds: []
requires: []
safety: false
done-when:
  - ".logic-loom/scripts/python/validate-plugin-manifests.py reads .logic-loom/config/retired-plugins.txt"
  - "none of the files this update touches names release-migrations.conf or release-migrations.sh"
check: retired-plugins-tolerated.check.sh
project-data: false
---

## What changed and why

If an old retired plugin directory is still under `plugins/`, the harness checks
used to hold it to today's rules and fail on its old shape. They now read the one
flat list of retired names and skip those directories. The earlier migration
table that did this job no longer ships, so nothing may point at it any more.

## What a stock file looks like after

The manifest validator reads `.logic-loom/config/retired-plugins.txt`, and none of
the files this update touches mention `release-migrations.conf` or
`release-migrations.sh`.
