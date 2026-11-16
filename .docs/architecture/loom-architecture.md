# LogicLoom Architecture

**Status**: v6.1.0 (authoritative)
**Constitution**: v3.3.0 (16 principles)
**Migration source**: SDD-Workflow v5.0.0 → LogicLoom (workflow-scope cutover)
**Reference**: Anthropic, "How we built our multi-agent harness."

---

## 1. Identity

- **Name**: `logic-loom` (slug) / **LogicLoom** (display)
- **Version**: v6.1.0
- **Repository layout**: three-layer separation, see §2.
- **Shape**: a durable **governance core** (constitution, hooks, memory, plugin
  chassis) plus **interchangeable workflow packs** layered on top. The
  vision/swarm pack (§3) and the SDD-waterfall pack (§4) are peers — neither is
  privileged. Governance is preserved as-is from v5.0.0.

## 2. Layers

LogicLoom keeps the three-layer separation introduced in v5.0.0; only the
namespace of layer-1 changes (`.specify/` → `.logic-loom/`).

| Layer | Path | Contents |
|-------|------|----------|
| 1. Governance + infra | `.logic-loom/` | constitution.md, lib/ (logging.sh, policy.sh), scripts/, templates/, config/, plans/, tests/ |
| 2. Harness integration | `.claude/` | hooks/, commands/ (bridge-generated), context/, settings.json |
| 3. Capabilities | `plugins/` | All skills, agents, commands (plugin-first per Principle XVI) |

**Worker workspaces**: the vision/swarm pack uses `features/<feature-name>/`
(vision.md, prd.md, plan.md, sprint output); the SDD-waterfall pack uses
`specs/###-name/` from v5.0.0. Both coexist — one per pack.

Full annotated tree: §15.

## 3. Vision / swarm pack — vision / PRD / plan / swarm

One workflow pack. Its loop is a 12-step pipeline; each step is gated by a
verifier or by the immediately downstream step's preconditions. `vision.md`
(step 4) and `/plan-review` (step 6) are **pack-internal gates** — they prevent
broad-spec cascade and worker collision within this pack, not across the
framework. Use this pack for exploratory or surface-bearing work with a
behavioral quality bar; use the SDD-waterfall pack (§4) when the task is
contract-first and fully specifiable up front.

1. **EnterWorktree** — isolate the feature on its own branch + working tree.
   `worktree-port-namespace.sh` writes `.loom-worktree-env` with the
   per-worktree port offset.
2. **`/swarm explore`** — read-only investigators sweep the codebase and
   external references; produces an exploration report under
   `features/<name>/explore/`.
3. **`/research`** — optional jury-on-demand multi-LLM research call (see §9).
4. **`/create-prd`** — auto-detect existing vision.md; produce vision.md
   (if absent) + prd.md from exploration + research artifacts.
5. **plan-mode** — Claude drafts `features/<name>/plan.md` as a DAG (see §5).
6. **`/plan-review`** — separate-context reviewer grades the plan against
   the PRD before any code is written. Blocks `/swarm implement` on fail.
7. **`/swarm implement`** — DAG executor. Topologically sorts tasks, writes
   the `.loom-active-feature` marker (task scope) — and sets
   `LOOM_ACTIVE_FEATURE`/`LOOM_ACTIVE_TASK` — before dispatching each worker so
   the freeze-write-scope hook gates writes (see §6).
8. **Test + fix** — implementor task runs project test command, iterates on
   failures up to its rubric budget.
9. **`/review-team`** — four reviewers run in parallel: security, quality,
   performance, and the behavioral evaluator (see §8).
10. **`/git-push`** — gated git workflow (Principle VI). Opens PR.
11. **`/code-review`** — diff-level correctness review on the PR.
12. **`/retro`** + **ExitWorktree** — write a short retrospective; tear down
    the worktree.

## 4. SDD-waterfall pack

A peer workflow pack to §3 — fully first-class, not a fallback:

- `/specification` — three-phase SDD waterfall (spec → plan → tasks).
- `/build-team` — sequential architect → implementor → reviewer.
- `/fullstack-team` — parallel frontend + backend + database team.
- `/finalize` — pre-commit constitutional compliance validator.

Choose the waterfall pack when the task is constrained, contract-first, and
benefits from a fully specified up-front design. Choose the vision/swarm pack
(§3) when the task is exploratory, surface-bearing, or has a quality bar that
needs behavioral grading. All packs share the governance core (§12), plugin
chassis, and distribution machinery.

## 5. Plan-as-DAG handoff contract

`features/<name>/plan.md` is the single source of truth between plan-mode
and `/swarm implement`. The plan body is a YAML-ish DAG in a fenced
code block; sections after the DAG are prose.

### YAML schema

```yaml
sprints:
  - id: 01
    description: "Foundations"
    tasks:
      - id: T01
        description: "Add logging.sh DEBUG default"
        owns:
          - .logic-loom/lib/logging.sh
        freeze:
          - .logic-loom/memory/constitution.md
        depends_on: []
        rubric:
          - test: "set -u sourcing logging.sh does not exit nonzero"
          - lint: "shellcheck clean"
      - id: T02
        description: "Wire helper into policy.sh"
        owns:
          - .logic-loom/lib/policy.sh
        freeze: []
        depends_on:
          - T01
        rubric:
          - test: "policy.sh unit tests pass"
```

### Rules (v0.1)

- **Topological sort**: Kahn's algorithm. Cycles are a parser error;
  `/swarm implement` refuses to dispatch.
- **One-task-one-owner**: if two tasks declare the same path in `owns`, the
  plan is rejected. Prevents write races.
- **Per-task rubric**: every task must declare at least one rubric item
  (`test:`, `lint:`, or `manual:`). `/review-team` checks before
  dependents are dispatched. A failing rubric blocks downstream tasks.
- **Freeze list**: optional explicit denylist. Defense-in-depth on top of
  `owns`. Enforced by the freeze-write-scope hook (see §6 and
  freeze-scope-protocol.md).
- **Sprint order**: sprints run sequentially. Within a sprint, v0.1
  dispatches tasks sequentially in topological order; **parallel waves are
  deferred to v0.2**.

> **Hook handoff.** This nested-YAML schema is the model-side SSOT that
> `/swarm implement` parses. The freeze-write-scope hook does **not** parse it
> directly. Before each dispatch, `/swarm implement` resolves the active task's
> `owns:`/`freeze:` lists and writes them into the repo-root marker file
> `.loom-active-feature` (a flat, hook-readable form); the hook reads the
> marker on every write. See §6 and freeze-scope-protocol.md.

## 6. Hook architecture

Every LogicLoom hook is wired in **`.claude/settings.json` at the repo root**.
That wiring is what makes a hook load — not where its script sits. Scripts live
in two trees: the constitutional guard scripts under
`plugins/loom-governance/hooks/scripts/` (invoked by path from root; **not**
loaded as plugin hooks — see governance-threat-model.md § *Floor housing*), and
the rest under `.claude/hooks/`. Three categories:

### Governance-core hooks (preserved from v5.0.0)

These are the durable governance core. They enforce the constitution at the
harness boundary, independent of which workflow pack is active.

| Hook | Script path | Event | Purpose | Principle |
|------|------|-------|---------|-----------|
| `governance-preflight.sh` | `.claude/hooks/user-prompt-submit/` | UserPromptSubmit | Injects governance context + domain detection + memory context. Recitation depth is mode-controlled (see below) | I–XVI |
| `git-safety-gate.sh` | `plugins/loom-governance/hooks/scripts/` | PreToolUse (Bash) | Forces explicit approval on any git mutation (commit, push, branch, merge, history edit). Runs in every mode | VI |
| `subagent-git-guard.sh` | `plugins/loom-governance/hooks/scripts/` | PreToolUse (Bash) | Denies MUTATING git from a subagent; an allowlisted read-only subset is permitted, `gh` is categorically denied | VI |
| `protect-governance-files.sh` | `plugins/loom-governance/hooks/scripts/` | PreToolUse (Bash + Write\|Edit\|MultiEdit\|NotebookEdit) | Protected-surface writes → subagent deny / main ask | VI, XV |
| `guard-dangerous-commands.sh` | `.claude/hooks/` | PreToolUse (Bash) | Gates destructive bash commands; never auto-runs git | VI, XI |

**Governance mode (`LOOM_GOVERNANCE_MODE`)** — env > `.logic-loom/config/governance.conf`
> built-in default. Hook enforcement (git-safety gate, dangerous-command guard,
freeze-scope) runs regardless of mode; the mode only tunes the **model-side
assist** injected on each message:

- **`lean`** (default) — hooks enforce; no per-message compliance recitation.
  Correct for flagship Opus-class models that follow the governance section of
  CLAUDE.md directly. The mandatory per-message 4-step ceremony is not run.
- **`strict`** — hooks enforce **and** the explicit step-by-step compliance
  assist is re-injected on every message. Graceful-degradation path for weaker
  / non-flagship models.

### LogicLoom hooks (new in v6.0.0)

All three live in `.claude/hooks/`.

| Hook | Event | Purpose |
|------|-------|---------|
| `worktree-port-namespace.sh` | SessionStart | Computes per-worktree port offset; writes `.loom-worktree-env` sidecar so dev servers do not collide across parallel features |
| `context-cap-warn.sh` | UserPromptSubmit | Warns when context usage approaches 800K of the 1M window; surfaces a hint to compact |
| `freeze-write-scope.sh` | PreToolUse (Write\|Edit\|MultiEdit\|NotebookEdit) | Enforces plan-as-DAG file ownership at write time; see freeze-scope-protocol.md |

## 7. /swarm modes

`/swarm` is the unified multi-agent dispatch command. It has three modes:

- **`explore`** (read-only) — spawns investigator workers with Read/Grep/Glob
  tools only. Writes a single exploration report; no code edits. Used in the
  vision/swarm pack at step 2 (§3).
- **`implement`** (DAG executor) — reads `features/<name>/plan.md`, performs
  topological sort, dispatches one worker per task. Before each dispatch, it
  writes the repo-root marker `.loom-active-feature` with the task's resolved
  `owns:`/`freeze:` scope (and sets `LOOM_ACTIVE_FEATURE`/`LOOM_ACTIVE_TASK`
  env vars as an override) so the freeze-write-scope hook can resolve the
  active scope and gate writes to that task's `owns:` list. The marker is torn
  down after the worker returns.
- **`generic`** (team-orchestration) — the general multi-agent dispatch mode
  behind the team commands (`/build-team`, `/fullstack-team`, `/review-team`);
  preserves the v5.0.0 behavior.

`/swarm` without a mode flag selects `generic` for backward compatibility.

## 8. /review-team 4-reviewer architecture

`/review-team` spawns four reviewers in parallel via the team-orchestration
skill:

1. **Security** — static review against the threat model.
2. **Quality** — static review against the constitution and project style.
3. **Performance** — static review for latency / allocation / N+1 patterns.
4. **Evaluator (behavioral)** — loads the running surface, takes
   accessibility-tree snapshots, grades against vision.md success criteria.
   See `evaluator-protocol.md` for the full rubric and synthesis rule.

**Functionality-fail override**: if the evaluator returns `fail` on the
Functionality rubric item, the team verdict is `fail` regardless of the
other three reviewers. Beautiful-but-broken is never shipped.

## 9. /research jury-on-demand

`/research` is the multi-LLM tribunal research command. A query-type classifier
picks 1–3 judges instead of always calling all three (Claude / OpenAI / Gemini):

- Fact-lookup queries → 1 judge.
- Reasoning queries → 2 judges + cross-vote.
- High-stakes / architectural queries → 3 judges + tribunal vote.

The `--judges all` flag preserves the v5.0.0 behavior for callers that want
deterministic three-way voting. Reference: arxiv 2512.01786 (Jury on Demand).

## 10. Memory architecture

The `loom-memory` plugin is preserved unchanged. It injects relevant project
memory (past specs, tasks, sessions) into `additionalContext` via the
preflight hook.

**Deferred**: a 3rd-party memory tier (Mem0 / Letta) was scoped during
migration research and **deferred** as out-of-scope. See §13.

## 11. Third-party discovery

LogicLoom does not run its own plugin marketplace. Plugin and skill discovery
is delegated to the surrounding ecosystem:

- **Skills and plugins**: Anthropic Claude Code Plugin Marketplace.
- **MCP servers**: Docker MCP Toolkit (310+ containerized servers, `mcp-find`
  / `mcp-add` / `mcp-config-set` tools).

The v5.0.0 `mcp-servers/sdd-marketplace/` MCP server is retired.

## 12. Constitutional governance

The 16-principle constitution (v3.3.0) at `.logic-loom/memory/constitution.md`
is the durable governance core shared by every workflow pack. Principles I–XVI
and their enforcement (preflight hook, git-safety gate, finalize validator,
agent delegation rules) remain authoritative across all packs.

Quick reference (full text in constitution.md):

- **I** Library-First, **II** Test-First, **III** Contract-First (immutable).
- **VI** Git Approval — no autonomous git operations.
- **X** Agent Delegation — specialized work must be delegated.
- **XI** Input Validation — load-bearing for the freeze-write-scope hook.
- **XVI** Plugin-First Architecture — all new features ship as plugins.

## 13. Future work

Items scoped during May 2026 frontier-research review and **deferred** (not yet
shipped as of v6.1.0):

- **STORM write-arbiter** (arxiv 2605.20563) — multi-writer arbitration for
  long-form planning artifacts.
- **Policy Invariance jury smoke-test** (arxiv 2605.06161) — adversarial
  prompt-injection smoke test for `/research` jury composition.
- **Async subagents** — fire-and-forget task dispatch with later harvest.
- **Magentic ledger** — explicit shared state ledger across multi-agent runs.
- **Cursor parallel-detect** — pre-dispatch parallelizability analysis on
  plan DAGs (would enable §5 parallel waves).
- **Cost preview** — pre-flight token/dollar estimate before `/swarm`
  dispatch.
- **Screen-recording on evaluator fail** — Devin 2.2 pattern; capture short
  video of the failing interaction. Requires chrome-devtools MCP support.
- **Property-based testing branch** for the evaluator's non-UI branch
  (fast-check / Hypothesis). See evaluator-protocol.md §Future work.
- **Three-tier memory upgrade** — Mem0 or Letta integration as a 3rd-party
  memory tier alongside loom-memory.
- **Sherlock-style replay debugging** (arxiv 2511.00330) — deterministic
  replay of failed worker dispatches.

## 14. References

- Anthropic, "How we built our multi-agent harness." See
  `.cortex/memory/reference_anthropic_harness_design.md` for indexed notes.
- Garry Tan / gstack — gstack cross-comparison. See
  `.cortex/memory/reference_gstack_research.md`.
- arxiv 2511.00330 — Sherlock (deterministic replay).
- arxiv 2512.01786 — Jury on Demand (query-type-driven judge selection).
- arxiv 2605.20563 — STORM (multi-writer write arbitration).
- arxiv 2605.06161 — Policy Invariance (jury adversarial robustness).
- `.docs/architecture/evaluator-protocol.md` — 4th-reviewer behavioral
  grader protocol.
- `.docs/architecture/freeze-scope-protocol.md` — freeze-write-scope hook
  protocol.

## 15. Directory structure

The annotated repository tree. `plugins/` entries are listed in CLAUDE.md §
Plugin Registry, which tests parse; this section is not parsed.

```
VISION.md                              # Foundational product north-star (living; peer to the constitution)

.logic-loom/
  memory/
    constitution.md                    # 16 principles (v3.3.0) — upstream core, do not fork-edit
    amendments.md                      # OPTIONAL, fork-owned: project named mandates (additive only)
    todos.md                           # Level-0 SSOT, ACTIVE half — cross-cutting non-feature work
                                       # being worked / next up / waiting on an answer already asked for
    backlog.md                         # Level-0 SSOT, DEFERRED half — same grammar, same id space,
                                       # different question: "what should I bring up later".
                                       # Split so today's item isn't buried between two you
                                       # decided six weeks ago not to do. Grammar is normative
                                       # in backlog.md; todos.md points at it (one parser, one id
                                       # space, next id DERIVED via lint-backlog.sh --next-id)
    constitution_update_checklist.md
  scripts/bash/                        # Workflow automation + plugin bridge
  templates/                           # vision-template, prd-template, plan-template, ...
  config/
    governance.conf                    # Governance mode (lean / strict)
    models.conf                        # Documented role→tier convention + current flagship
    gate-policy.conf                   # LIVE — which git/gh operations ask vs run silent
    project.conf                       # Project identity (slug / name / id_prefix). Ships UNSTAMPED
                                       # (`__UNSET__`) so no cloner inherits our slug
    environments.conf                  # Environment + promotion-order DECLARATION. Ships FULLY
                                       # COMMENTED OUT — an active default would assert a topology
                                       # a cloner does not have. Declaration only; no deploy engine
    memory-backend.conf                # LIVE — one key, memory_backend = repo | project.
                                       # PROTECTED (declared via protected_paths in governance.conf)
    brain.conf                         # Advisory thresholds for the .cortex/ liveness/load signal.
                                       # PROTECTED, same as memory-backend.conf above
    architecture.conf, framework-upstream.conf
  lib/                                 # Shared shell libs (policy.sh, logging.sh)

plugins/                               # Harness plugins — registry: CLAUDE.md § Plugin Registry

.claude/
  commands/                            # Bridge-generated from plugins
  context/                             # Modular context loaders
  hooks/                               # Governance + LogicLoom hooks

features/                              # Swarm pack: per-feature workspaces (vision/PRD/plan/sprints/retro)
specs/                                 # SDD pack: waterfall specs

.cortex/                                # Project knowledge layer: raw/ (immutable captures), wiki/
                                       # (concepts/ + decisions/, cited sources), index/ (human
                                       # pointers), memory/ (durable memory; the default backend),
                                       # DISTILL-LOG.md. Ships holding only README.md; created on
                                       # first use, same treatment as artifacts/ and web/. Stripped
                                       # at template release except the README, which is stubbed.
                                       # Contract: `.cortex/README.md` — the promotion path and the
                                       # three-signal table live there (§ What checks what)

artifacts/                             # Standalone deliverables: who/what/why/where —
                                       # vision, research, forensics, docs. NEVER a plan
                                       # (sequencing belongs to plan.md / tasks.md).
                                       # Create on first use; contents are project-owned
                                       # and are stripped at template release.
                                       # Mostly hand-authored + committed; a GENERATED
                                       # deliverable belongs here too and is ALSO tracked
                                       # (artifacts/backlog-dashboard.html) — licensed by
                                       # the fail-closed freshness gate
                                       # .logic-loom/scripts/bash/check-generated-freshness.sh.
                                       # Its machine intermediate (.logic-loom/backlog-index.json)
                                       # stays gitignored: track only what a human opens.

web/  (or apps/<name>/)                # Product app (own package.json) — see Harness ↔ product boundary

.docs/
  architecture/loom-architecture.md    # Full architectural reference (LogicLoom shape)
  policies/
```
