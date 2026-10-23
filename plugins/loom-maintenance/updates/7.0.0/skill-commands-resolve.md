---
id: skill-commands-resolve
title: /cross-check and /graph name things that exist
purpose: /cross-check passes the model the resolution order its own page documents, and the project-graph skill, the /graph command and the convention doc name the published @optave/codegraph package instead of one that does not exist.
touches:
  - plugins/loom-orchestrator/skills/cross-check/SKILL.md @both
  - plugins/loom-orchestrator/skills/project-graph/SKILL.md @both
  - plugins/loom-orchestrator/commands/graph.md @both
  - .docs/architecture/project-graph-convention.md @both
adds:
  - tests/contract/test_shipped_skill_commands.sh @template
requires: []
safety: false
done-when:
  - "plugins/loom-orchestrator/skills/cross-check/SKILL.md runs codex with -m and the CROSS_CHECK_OPENAI_MODEL override, falling back to the OpenAI model listed in models.conf"
  - "none of the four documents names @optave/ops-codegraph-tool"
  - "the project-graph skill, the /graph command and the convention doc each name @optave/codegraph"
check: skill-commands-resolve.check.sh
project-data: false
---

## What changed and why

Two shipped instructions did not do what they said.

The `/cross-check` page documents how the reviewing model is chosen: an environment
override first, then the default listed in `models.conf`. The command it told the
assistant to run never passed a model at all, so a deep review quietly used whatever
the Codex CLI defaults to. The command now carries the model flag and reads the
override.

The project-graph skill, the `/graph` command and the convention page told you to
install `@optave/ops-codegraph-tool`, a package that is not on the npm registry, so
the install step failed. They now name the published `@optave/codegraph`.

## If you changed these files

The update holds a file you edited and an adapter brings in the two corrections
(the model flag, the package name) and keeps the rest of your text.

## What a stock file looks like after

In `cross-check/SKILL.md` the `codex exec --sandbox read-only` example includes
`-m "${CROSS_CHECK_OPENAI_MODEL:-<default>}"`. The three graph documents say
`@optave/codegraph` wherever they name the package.
