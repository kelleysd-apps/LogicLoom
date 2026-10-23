# Contributing to LogicLoom Plugins

This guide is for people working inside a checkout of the LogicLoom repository
itself. Every `tests/contract/...` command below assumes that checkout — `tests/`
is deliberately not installed into a project that has adopted LogicLoom (it
tests the harness's own internals), so these commands only work here.

## Naming

New plugins use the `loom-` prefix (e.g. `loom-analytics`,
`loom-integration-slack`). The one exception is `sdd-specification`, which keeps
its legacy prefix — it **is** the SDD workflow. Do not rename existing plugins.

## Adding a Domain Brief

**Domains are briefs, not plugins.** The seven former `sdd-domain-*` plugins
(frontend, backend, database, testing, security, performance, devops) have been
collapsed into a consolidated **domain-brief registry** under
`plugins/loom-governance/domain-briefs/`. Each brief is a single Markdown file
surfaced at runtime via `get_domain_brief` (in
`.logic-loom/scripts/bash/common.sh`). Do **not** create a plugin for a new
technical domain.

To add or change a domain:

1. **Add the brief**:
   ```bash
   cp plugins/loom-governance/domain-briefs/backend.md \
      plugins/loom-governance/domain-briefs/yourname.md
   ```
   Edit it down to a focused worker brief for that domain. See
   `plugins/loom-governance/domain-briefs/README.md` for the brief format.

2. **Wire detection keywords**: add `keyword=yourname` lines to
   `plugins/loom-orchestrator-hook/config/domains.conf` so the
   governance-preflight hook can surface the brief as a swarm/team worker
   recommendation.

3. **Verify**:
   ```bash
   bash tests/contract/test_memory_search.sh   # exercises get_domain_brief
   ```

## Creating a Plugin

1. **Required structure**:
   ```
   loom-yourname/
   ├── .claude-plugin/plugin.json    # Manifest (required)
   ├── skills/                       # At least 1 skill
   │   └── yourname-operations/
   │       └── SKILL.md
   ├── agents/                       # At least 1 agent
   │   └── yourname-specialist.md
   └── README.md                     # Documentation (required)
   ```

2. **plugin.json requirements**:
   - `name`: Must start with `loom-`
   - `dependencies`: Must include `loom-governance`
   - `version`: Semantic versioning

   These three are **conventions CI does not check**. The full field-by-field
   spec — every field in use, required vs optional, types, the optional `eval`
   block, and exactly what CI enforces versus what is convention — is
   [`plugins/MANIFEST-SCHEMA.md`](MANIFEST-SCHEMA.md). Validate locally with:

   ```bash
   python3 .logic-loom/scripts/python/validate-plugin-manifests.py
   ```

3. **Testing requirements**:
   - Skills must load without errors
   - Agents must have valid YAML frontmatter
   - Plugin must coexist with other LogicLoom plugins
   - No hook conflicts with the governance plugin

## Distribution

Plugins are bundled in-repo under `plugins/` and exposed through the command
bridge:

```bash
bash .logic-loom/scripts/bash/sync-plugin-commands.sh sync
```

LogicLoom no longer ships its own marketplace MCP. For third-party plugin
discovery and install, use the **Anthropic Claude Code Plugin Marketplace**
(`/plugin`) and the **Docker MCP Toolkit** gateway.

### No plugin registry index

Two separate facts, previously conflated. Stated plainly:

1. **The dropped marketplace MCP** (above) was a *server* for discovering
   **third-party** plugins. It is gone by decision, and that decision is
   documented.
2. **There is no registry index for this repo's own bundled plugins** — no
   `marketplace.json`, no `registry.json`, no list file. Discovery is a
   directory walk of `plugins/`, and adding a plugin requires no registration
   step anywhere. Until now this was simply undocumented, not decided.

`VISION.md` Thread #8 proposes adding a `marketplace.json`. That thread is
**unresolved** and is contradicted by a plugin-externalization proposal
recorded in the LogicLoom project's own internal history — do not build
against it yet.

See [`plugins/MANIFEST-SCHEMA.md`](MANIFEST-SCHEMA.md) § *The absent plugin
registry index*.

## Shipping a release

1. **Write a note for every adopter-facing change.** Anything an adopter
   receives or must act on (a retired or renamed plugin, a moved path, a
   changed default, a safety fix, a text edit in a file they own) ships as an
   improvement note at `plugins/loom-maintenance/updates/<release>/<id>.md`:
   one plain sentence on what it does for them, the files it touches, and an
   executable check. Format rules: `plugins/loom-maintenance/scripts/updates-lint.sh`.
   Retired plugin names also go in `.logic-loom/config/retired-plugins.txt`.
2. **Make the check able to fail.** A check that always passes proves nothing.
   `tests/contract/test_update_notes.sh` runs each check against a good tree
   (it must pass) and a planted defect (it must fail with a one-line hint).
3. **Ask what two copies each see.** For every change, ask what a 6.x copy and
   a 7.x copy each see: a 6.x copy runs its own, older `/update-framework` once
   (it has no handover step, so the CHANGELOG must say to accept the updater
   files and then run `/update-loom`), a 7.x copy goes through `/update-loom`.
   If the answer differs, or is "nothing", fix the note before shipping.
4. **Add a `### Migrating from …` subsection** to the `CHANGELOG.md` entry for
   the release whenever a note asks the adopter to do something by hand.
5. **Notes and the engine are protected paths.** `plugins/loom-maintenance/updates/`
   and `plugins/loom-maintenance/scripts/` are on `governance.conf`'s
   `protected_paths` list, so a subagent cannot write them and a main-agent edit
   raises an approval prompt for each file. Edit them in the main session and
   expect that prompt, or have a worker write the complete new file to a draft
   location and let the main session copy it in. After any change to a file listed
   in `plugins/loom-maintenance/updates/BUNDLE.sha256`, regenerate that manifest
   with the bundle generator in the LogicLoom repository (`--write`).
