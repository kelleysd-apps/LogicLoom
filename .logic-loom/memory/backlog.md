# LogicLoom Backlog — cross-cutting work to bring up LATER

**Level 0 of the Todo Architecture SSOT, deferred half.** Authoritative list for
work that is **not a feature** — governance, hooks, tests, CI, release tooling,
policy and documentation — and that has been **explicitly deferred**: a "decide
later", a recorded analysis with no consumer yet, an improvement that is real
but not needed today.

Its active half is `.logic-loom/memory/todos.md`: same grammar, same id space,
different question. **Backlog answers "what should I bring up later"; todos
answer "what am I doing".** An item that is being worked, is next up, or is
waiting only on an answer already asked for belongs *there*, not here — see
§ *Promotion* in that file for how an item moves, and for the rule that its id
never changes when it does.

**Nothing here is rejected.** A rejected idea gets written down as rejected (the
grammar's *Deliberately excluded* section is where that happens) and then
deleted. Everything in this file is work someone may pick up; it is filed here so
the reasoning survives and the next person hits it instead of re-deriving it.

Feature work does **not** belong in either file. It belongs in
`features/<name>/plan.md` (swarm pack) or `specs/###-name/tasks.md` (SDD pack).
Strategic direction does not belong here either — that is `VISION.md` § Open
Threads. **VISION threads are *direction*; backlog items are *work*.** A thread
may spawn one or more items; an item never supersedes a thread.

Full rationale and the SSOT hierarchy: `.docs/policies/todo-architecture-policy.md`.

---

## Item grammar (normative)

This section is the specification. A collector parses this file; a cross-project
aggregator consumes the collector's output. Keep it simple and keep it stable.

### Scope — where items are read from

Two rules, both required, and neither optional for a conforming collector:

1. **Items are read only from below the `## Items` heading**, to the end of the
   file or the next `## ` heading, whichever comes first.
2. **Fenced code blocks are skipped**, everywhere, including inside `## Items`.

Without these, the illustrative lines in this very section would be collected as
real items. Every illustrative id in this file uses the **reserved `ACME-`
prefix**: `ACME-…` ids are **examples inside fences and are never minted**. The
reservation is mechanical, not a convention — `lint-backlog.sh --next-id` emits
the declared `id_prefix` from `.logic-loom/config/project.conf` (`LOOM`), so the
counter cannot produce an `ACME-` id, and a real item written with one is an
authoring finding (class `prefix-mismatch`). The shipped stub
`.logic-loom/templates/project-backlog-template.md` uses the same prefix for the
same reason — keep the two in step.

Do **not** illustrate the grammar with an id from the project's own sequence. An
example numbered in the live range says the id is free while the counter is free
to mint it, and the file then contradicts itself the day it does.

### The line

```
- [ ] ACME-0042 — Short imperative title `status:open`
```

With an optional dependency tag and an optional indented body:

```
- [ ] ACME-0043 — Wire the collector into CI `status:blocked` `blocked_on:ACME-0042`
      Free prose. Any length. Indented at least two spaces. Belongs to the
      item above until the next `- [` at column zero.
```

**Full syntax, in order, left to right.** Every rule here is what a conforming
collector must implement, and matches the reference implementation in
`.logic-loom/scripts/bash/build-backlog-index.sh`:

1. **Marker.** The line begins at **column zero** with `- [ ] ` or `- [x] ` —
   hyphen, space, bracket, one space *or* a lowercase `x`, bracket, **exactly one
   space**. Leading indentation disqualifies the line: an indented `- [ ]` is
   body prose, not an item.
2. **Id.** Everything up to the separator, trimmed.
3. **Separator.** The **first** occurrence of ` — ` — space, U+2014 EM DASH,
   space. A hyphen, an en dash, or an em dash without surrounding spaces is not a
   separator. Later ` — ` occurrences are ordinary title text.
4. **Title.** Everything between the separator and the `status:` tag, trimmed.
   Free text, one line, may contain any character except a tab (tabs are
   normalised to spaces).
5. **Tags.** Backtick-wrapped `key:value` tokens, **after** the title,
   space-separated. `` `status:` `` is **required and must come first**; every
   other tag follows it. This is not cosmetic — the title is defined as the text
   preceding the `status:` tag, so a tag placed before it is swallowed into the
   title.
6. **Only the first occurrence of a tag is read.** A second `` `status:` `` or
   `` `blocked_on:` `` on the same line is silently ignored. Do not write one.
7. **Unknown tags are not parsed.** A `` `foo:bar` `` token after the `status:`
   tag is neither read nor rejected; it is invisible to the collector. Do not
   invent tags — see *Deliberately excluded*.

**Structural context.** Two rules from *Scope* plus two more, all enforced by the
collector:

- A `#`-prefixed line inside `## Items` sets the item's **heading** (the
  `source.heading` a collector derives). A `## ` line **ends** the section.
- A line that is neither an item line nor a heading is **ignored entirely** —
  including an item's indented body. **The body is for humans; no part of it
  reaches the index.** Put nothing in a body that a consumer needs.

Regex for the item line (POSIX ERE):

```
^- \[[ x]\] (LOOM-[0-9]{4,}) — (.+?) `status:(open|in_progress|blocked|done)`
```

The regex is a summary, not the specification — rules 5–7 above are not
expressible in it.

### Fields

| Field | Required | Form | Notes |
|---|---|---|---|
| checkbox | yes | `- [ ]` or `- [x]` | Human/GitHub affordance only. **Not** the parsed status. |
| id | yes | `LOOM-` + at least 4 digits | Immutable once minted. Never reused. Unique across the whole index. |
| separator | yes | ` — ` (space, em dash, space) | Separates id from title. First occurrence wins. |
| title | yes | one line, free text | No newline, no tab. Ends at the `status:` tag. |
| `status:` | yes | `open`\|`in_progress`\|`blocked`\|`done` | Closed vocabulary. Backtick-wrapped. **First tag on the line.** |
| `blocked_on:` | no | comma-separated entries | Each entry is an **id** or `external:<reason>`. See *Blocked on*. |
| body | no | indented lines under the item | Human detail. **Not parsed, not indexed.** |

### Ids

- Format `LOOM-NNNN`, zero-padded to at least four digits. Past `LOOM-9999`,
  widen to five digits; compare numerically, never lexically.
- **Syntax a collector accepts:** `[A-Z][A-Z0-9]*-[0-9]{4,}` — an uppercase
  alphanumeric prefix starting with a letter, a hyphen, then four or more digits.
  Note the parser accepts **any** conforming prefix; that a project's ids all use
  *its own* declared prefix is an **authoring lint**
  (`lint-backlog.sh`, class `prefix-mismatch`), not a parse rule. The two are
  separate on purpose: a collector that rejected a foreign prefix could not
  collect a backlog that had legitimately been renamed mid-life.
- **The prefix is immutable once the first id is minted.** It is declared once as
  `id_prefix` in `.logic-loom/config/project.conf`. Changing it afterwards
  strands every already-minted id — nothing rewrites them — and breaks every
  `blocked_on` reference that names one. Nothing enforces this; no hook reads
  `project.conf` and no collector rewrites this file. Pick it before the first
  item, then never touch it.
- **Allocated monotonically**: next id = (highest id ever present in this file) + 1.
  Ids are **never reused**, including after an item is deleted. If you delete a
  done item, its id stays burned — leave a `<!-- burned: ACME-0031 -->` comment
  or simply never reissue.
- **Immutable once minted.** Editing a title, status, body, or file position does
  not change the id. This is the whole point: a content-hash id churns on every
  wording edit, and a daily brief would then report the same item as new work.
  A visible short id survives rewording, reordering, and reformatting.

### Duplicate ids

An id identifies **exactly one** item. This is the strictest rule in the grammar
because it is the one a consumer depends on without being able to check it: the
id is the primary key, and two rows sharing one means "the item with id X" has no
answer.

The rule holds across the **whole index**, not just this file. Feature and spec
task ids are qualified `<dir>:<task-id>` by the collector and land in the same id
space, so a collision between two sources counts.

**A duplicate is fatal to the collector.** `build-backlog-index.sh` exits
non-zero, writes nothing, and leaves any previous index untouched. It does not
merge the rows, pick one, or drop one — a consumer cannot tell a dropped item
from a nonexistent one, so nothing is dropped quietly. `lint-backlog.sh` reports
the same defect as an advisory finding (class `duplicate-id`) while you author.

### Status

The vocabulary is closed at exactly four values: `open`, `in_progress`,
`blocked`, `done`. No others. **A collector encountering anything else must
error, not guess** — the reference implementation treats it as fatal and refuses
to write the index.

(That strictness is the **producer** obligation. A **consumer** of an already-
built index has the opposite obligation — see *Schema compatibility*.)

**Why a `status:` tag and not four checkbox glyphs.** A checkbox has two states
and cannot express four. The obvious extension — `[ ]`/`[~]`/`[!]`/`[x]` — was
rejected: `[~]` and `[!]` are not real checkboxes, they render as literal text on
GitHub, and every markdown formatter, editor plugin and "fix my todos" script in
existence treats the box as a two-state token it may normalise. Putting the
load-bearing value in a token that tools rewrite is how the status silently
becomes wrong.

So the two are split by audience: **the checkbox is for humans, the tag is for
the parser.** The rule is `- [x]` if and only if `` `status:done` ``; every other
status keeps `- [ ]`. The redundancy is deliberate and one-directional — the
collector reads `status:` and ignores the box. A mismatch is an authoring lint,
never an ambiguity.

### Blocked on

`` `blocked_on:` `` holds a comma-separated list. Each entry is trimmed;
**internal whitespace is preserved**. An entry is one of exactly two kinds:

| Kind | Form | Meaning |
|---|---|---|
| id reference | `ACME-0002` | Blocked by **another item in this index**. Must resolve to a real id. |
| external blocker | `external:<reason>` | Blocked by something **outside this index** — free text. |

```
- [ ] ACME-0044 — Depends on another item `status:blocked` `blocked_on:ACME-0042`
- [ ] ACME-0045 — Depends on a person `status:blocked` `blocked_on:external:maintainer decision on the proposal`
- [ ] ACME-0046 — Both at once `status:blocked` `blocked_on:ACME-0042,external:upstream release`
```

The two kinds are distinguished by the literal prefix `external:` **and nothing
else**. There is deliberately **no taxonomy of blocker kinds**, no
`blocker_type` field, and no structure inside the reason. The one distinction
that earns its place is *inside the index* vs *outside it*, because that is the
one a reader has to act on: an id reference clears when that item closes, and an
external blocker clears only when a human does something.

Rules:

- A reason is **required**: bare `external:` is an authoring finding. "Blocked,
  reason withheld" is the state this marker exists to end.
- A reason **may not contain a comma** — the comma is the list separator. Reword.
- `external` is a **reserved prefix**: no `features/` or `specs/` directory may
  be named `external`, because their task ids are qualified `<dir>:<id>` and
  would otherwise be indistinguishable from an external blocker.
- `lint-backlog.sh` checks id references against the id set (class
  `unknown-blocker`) and **exempts** `external:` entries from that check.
- A `status:blocked` item with no `blocked_on:` at all is legal but unhelpful —
  it tells a reader an item is stuck and refuses to say why. Prefer an
  `external:` reason.

### Source pointer

**Do not write one.** The collector derives an item's source from the file path
and the nearest preceding heading. Hand-written source pointers rot the moment an
item moves between headings, and they add authoring friction for information the
tool already has.

### Schema compatibility

The collector emits `schema_version` as a single integer. It is the **only**
compatibility signal, and producer and consumer have **opposite** obligations —
conflating them is what turns a closed vocabulary into a breaking change.

- **Producer (a collector) is strict.** It emits only the four `status` values
  and only the known `level` values, and treats anything else as fatal.
- **Consumer of an index is liberal.** On a `status` or `level` it does not
  recognise it must: carry the value through **verbatim** (never coerce, never
  map to a known value), **never drop the item**, bucket it under a catch-all,
  and not fail. Unknown object keys are ignored, not rejected.

**Additive — no version bump, no consumer change:** a new *optional* field; a new
value added to the `status` or `level` vocabulary; a new `source` sub-key. These
are safe only because the consumer rule above is written down in advance.

**Breaking — bump `schema_version`:** removing or renaming a field; making an
optional field required; changing a field's JSON type; changing the meaning of an
existing field or value; changing id syntax, the `<dir>:<id>` qualification, or
the `external:` marker; changing what `source_digest` is computed over.

A consumer reading a **higher** `schema_version` than it understands must say so
and stop, not guess. A **lower** one it may read.

This is a stated rule, not machinery. Nothing validates a consumer; there is no
negotiation, no capability list, no migration engine. One integer and this
paragraph is the whole mechanism.

### Deliberately excluded — do not add these

The following were considered and **rejected**. This paragraph exists so they are
not quietly re-added later:

- **owner** — this is a single-maintainer harness; an owner field is noise, and
  on a fork it is wrong on day one.
- **estimate / story points** — unverifiable, and nothing consumes them.
- **percent complete** — the four-value status is the whole progress model.
  Percentages invite made-up numbers.
- **priority** — file order is the priority. A separate priority field
  immediately disagrees with the order and then someone has to reconcile them.
- **per-item timestamps** — git already records when every line changed, more
  accurately than a hand-maintained date will.

A richer schema on day one is the classic failure of this design: the fields go
stale, the parser grows special cases, and authors stop adding items because the
ceremony costs more than the item is worth. Add a field only when a consumer
exists that cannot work without it.

### The grammar above is normative for BOTH streams

This section is the specification for `.logic-loom/memory/todos.md` as well as
for this file. There is **one** item grammar, one parser
(`build-backlog-index.sh`), one linter, and one id space; the two files differ
only in **scope** (deferred vs active) and in the `level` the collector derives
from the path — `backlog` here, `todo` there.

`todos.md` deliberately does not restate any of it. Two copies of a normative
grammar disagree the first time one is edited, and the tools implement exactly
one of them.

Ids are unique **across both files**, because `blocked_on:` references cross the
streams. The counter is **derived, never stored**: next id = (highest id present
in either file) + 1 — `lint-backlog.sh --next-id` computes it. A stored counter
would live in one file and be silently wrong the moment an item was appended to
the other. A colliding mint is caught mechanically: the linter reports it as
`duplicate-id` naming both files, and the collector treats a duplicate anywhere
across all sources as fatal — non-zero exit, no index written.

### Ship / strip

Both files **ship** as machinery — a cloner should inherit the grammar, the
two-stream shape and an empty item list, not this repo's maintenance items.
Their **content is harness-dev-specific**, so each has its own `stub:` entry in
`.logic-loom/scripts/bash/template-strip-manifest.txt`, exactly as `VISION.md`
has:

```
stub: .logic-loom/memory/todos.md   :: .logic-loom/templates/project-todos-template.md
stub: .logic-loom/memory/backlog.md :: .logic-loom/templates/project-backlog-template.md
```

Without an entry a file ships verbatim: `leak-guard.sh` only asserts that
*listed* paths are absent, so an unlisted new file is silently shippable. That
wiring is tracked as LOOM-0017 in `todos.md`.

---

## Items

### Provider portability — instruction files (DEFERRED: explore first)

**Deferred 2026-08-31, by decision, not by neglect.** Both items are real and
verified; what is missing is the exploration, not the will. LOOM-0047 changes the
INSTALL CONTRACT — it needs a new instruction-surface target, and getting that
shape wrong is expensive to walk back once adopters have installed against it.
LOOM-0046 is self-contained and could ship alone, but splitting the pair would
mean deciding our own file layout before knowing what the adopter-facing surface
has to look like, and the second answer constrains the first.

Nothing is broken for any current adopter: kori-beta runs Claude Code, which
reads CLAUDE.md. This becomes urgent the day someone switches to Codex, Cursor,
Gemini CLI or Aider, at which point the governance is not degraded but ABSENT.
Promote both together when the exploration is done.

- [ ] LOOM-0046 — Make AGENTS.md the single provider-neutral source; CLAUDE.md imports it `status:open`
      Raised 2026-08-31. Two problems, one root cause: CLAUDE.md (860 lines) and
      AGENTS.md (620 lines) duplicate content that a contract test and the Tandem
      Update Rules police by hand, and AGENTS.md is serving two masters — this
      harness treats it as an agent REGISTRY while every other provider treats it
      as the PRIMARY PROMPT file.
      Resolution: `CLAUDE.md` becomes `@AGENTS.md` plus Claude-only sections;
      the provider-neutral governance moves into AGENTS.md Tier 1 (already
      structured Tier 1 / Tier 2, so mostly relocation). Zero drift by
      construction, which retires the verbatim-duplication test and the manual
      tandem rules.
      NOT A SYMLINK, and this was checked rather than assumed. The Claude Code
      docs support `ln -s AGENTS.md CLAUDE.md` but only "if you don't need to add
      Claude-specific content", and state: "On Windows, creating a symlink
      requires Administrator privileges or Developer Mode, so use the @AGENTS.md
      import instead." Our CLAUDE.md is largely Claude-specific (hook wiring,
      slash commands, plugin bridge), so a symlink would force host detail into
      the provider-neutral file — backwards. `lib/fsops.js` also REFUSES symlinks
      outright (`REFUSE-SYMLINK`), so one interacts badly with the payload.

- [ ] LOOM-0047 — An adopter on a non-Claude provider gets ZERO LogicLoom governance `status:open`
      Raised 2026-08-31, VERIFIED in a real install (kori-beta, logicloom@6.6.1).
      This is the one that actually "breaks the harness if the user changes
      providers", and it is separate from LOOM-0046.
      `--claude-md` offers `rules` | `import` | `none`. All three put the
      harness's operating instructions in `.claude/rules/logicloom-*.md`, which
      only Claude Code reads. The payload also renames our AGENTS.md to
      `.logic-loom/AGENTS.md` — correct, it must not collide with theirs — so
      nothing LogicLoom installs is visible to Codex, Cursor, Gemini CLI or
      Aider.
      Evidence: kori-beta's own CLAUDE.md is a one-line `@AGENTS.md` import and
      its AGENTS.md is an Expo file. Grepped both after a clean 393-file install:
      NEITHER mentions LogicLoom. Open that repo in another provider and the
      governance is not degraded, it is absent.
      Needs a design decision before code: an `agents-md` install target (or a
      renamed flag covering all instruction surfaces) that offers to append a
      marked LogicLoom block to the adopter's AGENTS.md, under the same
      never-overwrite/fenced-merge rules as `.gitignore`. Changes the install
      contract, so: design doc first.
      Confirmed while investigating, and it closes a question open since the
      smoke test: rules WITHOUT `paths` frontmatter "are loaded at launch with
      the same priority as `.claude/CLAUDE.md`" (Claude Code docs). So `rules`
      mode does work — it just does not travel.

### Governance and constitution

- [x] LOOM-0013 — Decide whether Principles I and III should report SKIP for a harness-shaped repo `status:done`
      `constitutional-check.sh` still reports findings for Principles **I
      (Library-First)** and **III (Contract-First)** — no `libs/`, no contract
      files. These findings are *real for a shell/markdown harness*, and they are
      **not path bugs** (those were fixed in `26bac08`). Open question: should
      these principles report SKIP when the repo has no product workspace, rather
      than a permanent finding a reader learns to ignore? Deciding "no" is a valid
      outcome — but it should be decided, not left ambient.

- [ ] LOOM-0036 — Decide whether routing surfaces should be verified against disk — analysis done, decision deferred `status:open`
      **Considered and deferred on 2026-08-25, with the analysis already
      complete.** Do not re-derive this; what is left is a yes/no call, best made
      at the START of a cycle rather than on a release day.
      A **routing surface** is any table, trigger map, or dispatch regex that maps
      a command/skill/agent name to behaviour. The v6.5.0 cycle found that a
      five-month-old command consolidation (v5.1.0, commit `7b6bb69`, which merged
      `/specify` + `/plan` + `/tasks` into `/specification` and deleted three
      skills) had left stale references across roughly 30 files, because **nothing
      fails when a routing surface goes stale**. Fixing them consumed most of a
      release day.
      **Already verified — do not rebuild it.** (a) `plugins/*/.claude-plugin/plugin.json`
      inventory blocks, `tests/contract/test_plugin_manifest_schema.sh:246-315`,
      checked against disk in both directions (declared-but-absent AND
      on-disk-but-undeclared). (b) The `.claude/commands/*.md` <-> `plugins/*/commands/`
      bridge, `tests/contract/test_plugin_command_bridge.sh:66-160, 220-240`,
      bidirectional. (c) Seven individually named commands via a hardcoded
      allowlist at `test_plugin_command_bridge.sh:157-163` — an allowlist, not a
      general rule.
      **Not verified:** `.claude/context/{agents,skills,workflows}.md`,
      `.logic-loom/memory/{skill-activation-triggers,agent-collaboration-triggers}.md`,
      the `AGENTS.md` pack/skill/delegation tables, `CLAUDE.md`'s four Quick
      Command Reference tables, `constitutional-governance-agent-knowledge.md`,
      and — most notably — two *executable* dispatch regexes with zero test
      coverage: `load-context.sh:215,220` and `create-agent.sh:494`. Also
      `governance-preflight.sh:171-227`, where `test_orchestration_hook.sh:133-166`
      asserts the nudge fires but never asserts that the command it names resolves.
      **The proposal that was analysed:** extend `test_plugin_command_bridge.sh`
      (not a new suite — it already owns command-name truth) to extract
      `/[a-z][a-z-]*` tokens from a declared list of routing-surface files and
      assert each resolves to `.claude/commands/<name>.md`.
      **Why deferred.** (1) It needs an intentional-mention allowlist from day
      one: the repo deliberately names dead commands in prose — `AGENTS.md:199`
      explains that `/specify` no longer exists, and `.claude/context/skills.md:310-315`
      is a deprecated-to-current redirect table whose entire left column is dead by
      design. Every allowlist entry is a permanent future false-negative. (2) It
      would not catch the most likely future error: a row repointed at a command
      that exists but is the wrong one passes, stale *descriptions* (right name,
      wrong stated behaviour) are invisible, and bare skill/agent names without a
      `/` prefix are too noisy to match — so the middle column of every routing
      table stays unchecked. (3) The declared file list is itself an unverified
      routing surface; it goes stale silently, the same failure mode moved up one
      level. (4) Timing: this cycle was spent REMOVING checks that asserted things
      they did not actually verify. Adding a partially-effective gate on release
      day, against that backdrop, is the wrong moment.
      **The honest counter-argument**, so this record is not one-sided: it WOULD
      have caught the `/debug` row that took manual sweeping to find, and it WOULD
      catch the next consolidation's leftovers. The reviewer's own verdict was
      "modest value, real maintenance drag — I'd take it, scoped tight." This is a
      judgment call on timing and scope, **not a rejection of the idea**.
      **Alternative worth weighing next cycle:** stop hardcoding inventories in
      prose rather than testing them — a count or list that is not written down
      cannot go stale. That may be the better answer for the doc surfaces even if
      a test is right for the two executable regexes, which are the strongest
      candidates for coverage: live dispatch, zero tests today.

### Release, distribution and externalization

- [ ] LOOM-0005 — Decide the plugin-externalization direction `status:open`
      **Unblocked 2026-09-17.** LOOM-0010 resolved: VISION Thread #8's
      marketplace.json side (this repo becoming its own marketplace) is
      withdrawn — the code already chose externalize (no in-repo marketplace;
      defer to Anthropic's Claude Code Plugin Marketplace + Docker MCP Toolkit,
      per `CLAUDE.md`). That settles the *discovery-mechanism* question, but
      this item is a narrower, still-open decision: whether LogicLoom's own
      eight in-repo plugins should themselves be externalized to third-party
      sources. Not moot — the constraints below are unchanged and the decision
      has not been made.
      A **decision, not an implementation** (backlog §8.1). The in-repo residue is
      already cleared; what remains is the direction itself. Constraints, restated
      because they govern the decision:
      - Roughly **1.5 of 8** plugins could leave cleanly (`sdd-specification`, and
        parts of `loom-creation` after decoupling). That figure is a judgement
        call from dependency reading, not a proven decoupling; the `loom-creation`
        split in particular is unverified.
      - `loom-governance` **is** the hook floor — a user-disablable marketplace
        plugin is not a floor.
      - All **19** bridged commands are pointers into `plugins/` with **zero
        static fallback**. Removal deletes `/swarm`, `/research`, `/cross-check`,
        `/git-push`, `/promote`, `/update-framework`.
      - **Principle XVI requires every plugin to declare `loom-governance` as a
        dependency** — which a harness-agnostic third-party plugin cannot do.
        Externalization therefore needs a **constitutional amendment**, not just
        tooling.
      - **VISION Thread #8 pointed the opposite way** (make this repo its own
        marketplace via `marketplace.json`). One direction had to be withdrawn
        before either could be designed — hence the former block on LOOM-0010,
        now resolved (Thread #8 withdrawn 2026-09-17).
      *(constitutional)*

- [ ] LOOM-0006 — Resolve the `/promote <env>` name collision `status:open`
      `/promote` is stripped by **exact path** in the strip manifest
      (`plugins/loom-maintenance/commands/promote.md`, `.claude/commands/promote.md`),
      so a customer-facing `/promote <env>` would either collide with the
      maintainer release driver or force a manifest restructure. Documented and
      undecided. **Suggested resolution: `/deploy-promote <env>`.**

- [ ] LOOM-0035 — Consolidate `/promote` and `/promote-prod` into a single production-release command named `/promote-prod` `status:open`
      **Decided, not proposed.** The maintainer asked for this directly on
      2026-08-25, immediately after approving the 6.5.0 release: one command to
      promote to production/release, and it should be `/promote-prod`. What is
      open is the design, not the decision.
      Today there are two, and the split confuses people. `/promote` is the
      maintainer-only template release driver (dev-main into the sanitized `main`
      line), stripped at release so a customer never sees it. `/promote-prod` is
      the top rung of the environment promotion lifecycle: it gates, confirms,
      and calls the deploy seam the project owns. Both get called "promote to
      prod" in conversation; only one publishes a release.
      The real tension, stated so whoever picks this up does not rediscover it:
      `/promote` is stripped from a customer's clone and `/promote-prod` ships to
      customers. Merging them means either one command that behaves differently
      depending on whether it runs on the maintainer's dev line or in a
      customer's project, or a decision that the maintainer release path stops
      being a slash command at all. That choice is unmade and is the substance of
      the work.
      One contract must survive whatever consolidation happens: prod requires a
      **typed exact phrase that no flag, env var, or non-interactive path
      bypasses**. A merge that weakens it — or that lets the maintainer path
      inherit a lower confirmation strength — is not an acceptable answer.
      A second contract, added 2026-08-25 with evidence: the consolidated
      `/promote-prod` **must own GitHub Release publication**, not just tagging.
      Evidence — the release path created a git tag and stopped. Tags exist for
      **v6.3.0, v6.3.1, v6.4.0, v6.4.1 and v6.5.0; GitHub Releases exist for
      none of them.** The Releases page showed **v6.2.0 as "Latest" across five
      consecutive releases**, and nothing went red, because no step created a
      Release and no command asserted one existed. v6.5.0 was published by hand
      on 2026-08-25; the four back-releases stay unpublished by decision
      (writing notes after the fact is guesswork presented as a record).
      The mechanism now lives in `.github/workflows/release-tag.yml`, which
      creates a **draft** Release from the matching `## [X.Y.Z]` CHANGELOG
      section — read from the dev-main commit named by the snapshot's
      `Source-dev-main:` trailer, because `CHANGELOG.md` is in the strip
      manifest and does not exist in the sanitized tree the workflow runs on.
      `/promote` step 7 verifies it and fails the hand-off when it is missing.
      What consolidation must preserve: the mechanism stays in the **workflow**
      (a step that runs only when someone invokes the right command is exactly
      how this drifted for five releases), the Release is created as a **draft**
      and **published by a human**, and creation is **idempotent**. What
      consolidation must add: `/promote-prod` today only *checks* for a Release
      — it cannot drive the harness release path at all, since `/promote` is
      stripped from a customer's clone and `/promote-prod` ships to customers.
      That asymmetry is the same one this item already names, now with a
      concrete capability riding on it.
      **In scope of this item (2026-08-25 decision).** Three known defects in the
      release path are folded into this consolidation rather than done as
      separate work, and are filed so nothing is lost: **LOOM-0040** (pin the
      dispatch to the ref under test), **LOOM-0041** (a release preflight that
      asserts main's workflow copies carry the expected gates), and **LOOM-0042**
      (GitHub Release publication owned end to end). None of them is blocked on
      this item — they are scoped into it.
      **The shape of the consolidated command.** `/promote-prod` is the single
      production-release command, and it runs the whole cycle: preflight → bump →
      verify stamps → dispatch **pinned to the tested ref** → watch → verify the
      PR's checks actually **reported** → hand off for human merge → confirm the
      draft Release.
      Related to LOOM-0006, which is the other half of the same naming problem
      (a customer-facing `/promote <env>` colliding with the stripped release
      driver); resolving this one may resolve or reshape that one.
      References: this cycle's 6.5.0 release verdict, and `CLAUDE.md`
      § *Quick Command Reference — Environment promotion*, which currently
      documents the `/promote` vs `/promote-prod` distinction explicitly and will
      need updating.

- [ ] LOOM-0037 — Decide how to stop a fix to `promote-to-main.yml` from taking effect one release late `status:open`
      **From the v6.5.0 release day (2026-08-25). The original question here —
      "what opened those three Actions-authored PRs?" — is ANSWERED. What is
      still open is the property that answer exposed.**
      **The answer: `workflow_dispatch` runs the workflow from the DEFAULT
      branch.** `gh run view 32899320230 --json headBranch,headSha` returns
      `headBranch: main`, `headSha: 3d17c399…`. Every release dispatched that
      night executed **`main`'s copy**, which at that point was the **v6.4.1**
      workflow — not the `dev-main` copy being promoted.
      `git show v6.4.1:.github/workflows/promote-to-main.yml` has a step
      `- name: Publish via PR to main` (line 196) that calls `gh pr create` under
      the built-in `GITHUB_TOKEN`. That is what opened the three PRs. The
      GitHub behaviour they hit is not in doubt: a PR authored by `GITHUB_TOKEN`
      emits no `pull_request` event, so no workflow fires, and a PR with *no*
      checks looks identical to one whose checks all passed.
      **Corrected provenance — do not re-derive this a third time.** This item
      was filed asserting that "`/promote`'s docs say the workflow does not open
      the PR, but `promote-to-main.yml` now has a *Publish via PR to main* step
      that does". That assertion was then refuted against `dev-main` at
      `66b2e1b`, whose only publish steps are `Publish release branch (PR is
      opened with a user token)` (`:505`, pushes `release/$TAG`, prints the PR
      command to the job summary, and stops) and `Publish via direct push`
      (`:542`) — docs and workflow agree there. **Both claims were right about
      different files.** Nobody had noticed that the copy which *runs* is not the
      copy being *built*.
      **The consequence, which is the real finding: the version-binding gate
      added this cycle never ran for v6.5.0.** `bump-version.sh --check` occurs
      **0** times in the executed copy (`main@3d17c399`) and **2** times on
      `main` now, post-merge. The v6.5.0 stamps were correct only because the
      maintainer ran the bump by hand and verified it; the gate meant to enforce
      that was inert. Generalised: **any change to `promote-to-main.yml` is one
      release behind** — it cannot take effect until it has already shipped to
      `main`. That holds for every future fix to that workflow, and it is exactly
      the "a gate that does not actually run" class this release cycle was about.
      **What is open is the remedy; the options are recorded, not chosen:**
      1. **Verify after the merge, before trusting.** Treat the merge to `main`
         as the moment a workflow change becomes live, and add a post-merge check
         that the gates the maintainer believes are running are present in
         `main`'s copy.
      2. **Assert before dispatching.** Have `/promote` read `main`'s copy of
         `promote-to-main.yml` and refuse to dispatch unless it contains the
         gates this release expects — turning a silent one-release lag into a
         loud precondition failure.
      3. Some combination, or a dispatch that pins `ref` explicitly. Whoever
         picks this up decides; the point is that no remedy is in place today.
      **The close/reopen remediation is no longer needed from v6.6.0 onward** —
      recorded here rather than kept as a step. `origin/main` now carries the
      newer workflow: its publish step is `Publish release branch (PR is opened
      with a user token)` (`:505`), and no workflow on `main` calls
      `gh pr create` outside a job-summary `echo` (checked across all five:
      `branch-topology-guard.yml`, `leak-guard.yml`, `plugin-tests.yml`,
      `promote-to-main.yml`, `release-tag.yml`). The next dispatch therefore runs
      a copy that pushes the release branch and stops, and the PR is opened by a
      user token, which does emit `pull_request` events. The check that matters
      stays the same either way and should remain in the procedure: not "did
      anything fail" but "did any check **report**" — the
      `statusCheckRollup | length` must-be-nonzero probe already printed at
      `promote-to-main.yml:530-534`.
      Related: LOOM-0035 (consolidating the promote commands) will rewrite this
      procedure anyway — sequence accordingly.

- [ ] LOOM-0040 — Pin the release dispatch to the ref under test (`gh workflow run --ref dev-main`) `status:open`
      **Scoped into LOOM-0035** — the consolidated `/promote-prod` is the vehicle;
      this is not separate work and is not blocked on anything. Filed on
      2026-08-25 so the fix is not lost inside the larger consolidation.
      `promote-to-main.yml` is `workflow_dispatch`. Dispatching it without
      `--ref` makes GitHub run the copy of the workflow that lives on the
      **default branch** (`main`) — not the branch being promoted. Confirmed
      during the v6.5.0 release: `gh run view 32899320230` reported
      `headBranch: main`, `headSha: 3d17c399`, i.e. main's **v6.4.1** copy.
      Two verified consequences, both from that run:
      - The version-binding gate added in v6.5.0 **never ran**:
        `bump-version.sh --check` occurs **0×** in the copy that executed and
        **2×** on `main` now. The stamps were right only because the maintainer
        bumped by hand.
      - Main's older copy still had a `Publish via PR to main` step opening the
        PR under `GITHUB_TOKEN`. A `GITHUB_TOKEN`-authored PR emits no
        `pull_request` event, so no checks fire — which is why three PRs arrived
        with **zero checks** and each needed a close/reopen under a user token.
      The fix is one flag: `gh workflow run … --ref dev-main`.
      `gh workflow run --help` documents `-r, --ref`, and `promote-to-main.yml`
      exists on `dev-main` (verified). Historical note so nobody "fixes" it the
      wrong way: the workflow file must **also** remain on the default branch —
      that is what makes it dispatchable at all.
      Relationship to LOOM-0037: that item records the general property (a change
      to `promote-to-main.yml` takes effect one release late) and leaves the
      remedy open. This item is the concrete remedy for the **dispatch** half of
      it; LOOM-0041 covers the half pinning cannot reach.

- [ ] LOOM-0041 — Add a release preflight that asserts main's workflow copies carry the expected gates `status:open`
      **Scoped into LOOM-0035** — the consolidated `/promote-prod` owns this
      preflight. Decided, not blocked; filed 2026-08-25 so it is not lost.
      Pinning the dispatch ref (LOOM-0040) fixes `promote-to-main.yml`. It does
      **not** fix `release-tag.yml`, which is `push:`-triggered: GitHub runs the
      workflow file **at the pushed commit**, so a change to it lands *with* a
      release rather than before it, and therefore first takes effect one release
      later. There is no ref to pin. The only remedy is to make it **visible**.
      What to build: before dispatching, assert that the copy of each release
      workflow that will actually run contains the steps this release expects —
      e.g. `bump-version.sh --check` and the draft-Release step — and **fail
      loudly, naming what is missing**.
      Why it matters, with evidence: without such an assertion a gate can be
      inert and nothing says so. That is exactly what happened in v6.5.0 —
      `bump-version.sh --check` occurred **0×** in the executed copy
      (`main@3d17c399`) versus **2×** on `main` now, and the run reported
      `headBranch: main` (`gh run view 32899320230`). Nothing went red.
      Relationship to LOOM-0037: this is remedy option 2 in that item ("assert
      before dispatching"), generalised to every release workflow rather than
      just `promote-to-main.yml`.

- [ ] LOOM-0042 — Make GitHub Release publication belong to the consolidated production-release command `status:open`
      **Scoped into LOOM-0035** — decided, not an open question, and not blocked.
      Filed 2026-08-25 to keep the capability explicit rather than buried.
      Shipped in v6.5.0 (`5c8b25f`): `release-tag.yml` now creates a **draft**
      GitHub Release from the matching CHANGELOG section, and `/promote` verifies
      it exists. `/promote-prod` today can only *verify* — it cannot drive
      publication, because `/promote` is stripped from a customer's clone while
      `/promote-prod` ships, and there is no route between them until LOOM-0035
      lands. The consolidated command must own this **end to end**.
      Evidence for why it matters: **no GitHub Release was published between
      v6.2.0 and v6.5.0** — five versions with tags and no Release entry —
      because `release-tag.yml` created only the tag and nothing enforced the
      rest. v6.3.0–v6.4.1 are deliberately left unpublished: writing release
      notes months after the fact is reconstruction presented as a record.
      Constraints carried over from LOOM-0035 and not up for renegotiation: the
      mechanism stays in the **workflow** (a step that runs only when someone
      invokes the right command is how this drifted for five releases), the
      Release is created as a **draft** and **published by a human**, and
      creation is **idempotent**.

- [x] LOOM-0012 — Reconcile or remove the `loom-orchestrator` manifest inventory counts `status:done`
      The manifest declares `commands.count: 8` / `skills.count: 10`; disk has
      **9 and 11** (the `graph` command and skill). Harmless today, but it proves
      the inventory blocks are **documentation, not an index** — nothing
      reconciles them, so they will drift again. Decide: drop the counts, or
      generate them.

### VISION threads awaiting work

Direction lives in `VISION.md`; these are the *work* those threads imply.

- [ ] LOOM-0008 — Settle graph-layer placement (VISION #4) `status:open`
      Now a **relocation** job rather than greenfield: the graph layer exists
      (`.logic-loom/graph/`, `/graph`), so the thread is about where it should
      live and what it belongs to, not whether to build it.

### Backlog schema — deferred, not rejected

Schema extensions raised by a cross-provider design review of the published
index contract, plus one identity-stamping item. Each is a **real** improvement
and none is needed today: there is no monorepo, no cross-project rollup consumer,
and no second index generation. Principle V (Progressive Enhancement) applies —
build a field when a consumer exists that cannot work without it, not when one
can be imagined. They are minted here so the analysis is recorded rather than
lost, and so the next person hits the reasoning instead of re-deriving it.

- [ ] LOOM-0018 — Add a monorepo-scoped `project.id` to the backlog index `status:open`
      `project.slug` identifies a **repository's** project. In a monorepo with
      several products under `apps/<name>/`, one slug cannot distinguish work in
      `apps/a` from work in `apps/b`, so an aggregator collecting from a monorepo
      gets one undifferentiated pile.
      Deferred because **this repo is not a monorepo and has no product workspace
      at all** — `web/` and `apps/` do not exist. A scoping field with exactly one
      possible value is a field that is never exercised and therefore never known
      to work. Revisit when a second product workspace lands.
      Note the interaction with LOOM-0005 / LOOM-0010: how projects are scoped is
      entangled with the unresolved marketplace/externalization direction.

- [ ] LOOM-0019 — Decide whether the backlog schema needs parent/child grouping `status:open`
      The index is a flat list plus `blocked_on` edges. It cannot express "these
      six items are one epic", so a consumer cannot roll a group up to a single
      line in a brief.
      Deferred because the current substitutes are adequate at this size:
      `source.heading` already groups items (`### Governance and constitution`),
      and `blocked_on` already carries the only dependency that changes what can
      be worked next. A parent/child relation is a **second** grouping axis that
      will immediately disagree with the heading axis, and reconciling two
      groupings is exactly the class of ceremony the grammar's *Deliberately
      excluded* section exists to prevent.
      Revisit only when a real consumer needs a rollup that headings cannot give.

- [ ] LOOM-0020 — Consider an append-only tombstone registry for burned ids `status:open`
      The grammar says ids are never reused, including after deletion, and
      suggests a `<!-- burned: ACME-0031 -->` comment. Nothing enforces that: once
      a done item is deleted, its id vanishes from the file and the "next id =
      highest present + 1" rule can hand it out again.
      Deferred because **no id has been deleted yet** — every minted id is still
      in the file, so the failure mode has not occurred once. A registry is a
      second file that must be kept in sync with the first by hand, which is a new
      drift surface bought against a hypothetical.
      Cheaper interim mitigation if this ever bites: keep done items in the file
      rather than deleting them. Revisit the registry when the file is large
      enough that deletion becomes necessary.

- [ ] LOOM-0021 — Add a revision descriptor alongside `source_digest` `status:open`
      `source_digest` is only meaningful to a consumer that can **re-read the
      sources**. A remote aggregator holding just the JSON cannot recompute it, so
      for that consumer it is an opaque equal/not-equal token: no ordering, no
      provenance, no link to a commit. The review proposed replacing it with a
      revision descriptor.
      **Do not replace it — it does its actual job.** Local staleness detection is
      real and is the job it was built for, and that is now stated narrowly in the
      collector header rather than overclaimed. What is missing is the *separate*
      question "which revision is this", which needs a different field.
      Deferred because the only honest source of a revision is git, and the
      collector **runs no git by construction** — that boundary is asserted at
      runtime by a PATH shim in `tests/contract/test_backlog_index.sh`. Adding a
      revision field means either breaking that boundary or accepting a value
      passed in from outside, and neither should be decided without a consumer
      that needs it. Additive when it happens: a new optional field, no
      `schema_version` bump (see *Schema compatibility* in the grammar above).

- [ ] LOOM-0023 — Stamp this repo's own project identity without shipping it `status:open`
      `.logic-loom/config/project.conf` must ship as `__UNSET__` so a cloner
      never inherits our slug — `tests/contract/test_project_identity.sh`
      asserts exactly that, correctly. But LogicLoom's own dev tree therefore
      cannot stamp its identity either, so the tracked
      `artifacts/backlog-dashboard.html` renders as `__UNSET__ — Backlog` for
      the maintainer who looks at it daily.
      This repo is both the harness AND the template source, which is the same
      tension `VISION.md` already resolves: ours in dev, stubbed at promote.
      The fix is the established pattern, not new machinery — stamp
      `project_slug = logicloom` / `project_name = LogicLoom` /
      `id_prefix = LOOM` in dev, add a `history-scrub` rule (or a `stub:`
      manifest entry) that resets the three keys at promote, and retarget the
      six placeholder assertions to check the SANITIZED tree rather than the
      dev tree.
      `id_prefix = LOOM` is not a free choice: 22 ids are already minted with
      that prefix and the grammar declares the prefix immutable once minted.
      Recorded rather than done because retargeting a passing security-shaped
      assertion deserves its own change, not a drive-by during a merge.

### Environment promotion

- [ ] LOOM-0027 — Decide whether LogicLoom's own promotion line is declarable in `environments.conf` `status:open`
      This repository has a real promotion path — `dev-main` (integration) to
      `main` (the sanitized template line, published to cloners) — and now has a
      schema that could describe it. It declares nothing, because
      `tests/contract/test_environment_declaration.sh` § 2 correctly asserts the
      SHIPPED config has no uncommented `environment =` line: an active
      declaration would hand every cloner a topology they do not have.
      Same tension as LOOM-0023, one file over, and the same resolution is
      available: ours in dev, stubbed at promote. Worth deciding rather than
      leaving implicit — the alternative answer, that the harness's own release
      line is deliberately NOT an "environment" in this schema's sense, is also
      defensible and should be written down if chosen.

- [ ] LOOM-0028 — Teach the environment scaffolder a non-GitHub CI provider `status:open`
      `/scaffold-environments` only knows how to write a GitHub Actions
      workflow. On a repo whose detected CI provider is GitLab, CircleCI,
      Jenkins, or Azure Pipelines it SKIPS the `ci-guard` target with a typed
      reason and points at `environment-promotion-policy.md` § 3 to port by hand.
      That is deliberate — guessing at another provider's syntax would ship a
      gate that silently never fires. But it means the branch-boundary check,
      which the policy calls the one thing that turns a convention into a
      boundary, is unavailable to a non-GitHub project.
      Not obviously worth building: one template per provider, but each needs its
      own fail-closed idiom AND its own answer to "is the workflow evaluated from
      the base branch?" — GitHub's tamper-proof-by-placement property does NOT
      generalize, and a ported gate lacking it is weaker in a way the copy would
      not advertise. Decide whether to add providers or to state the limitation
      permanently.

- [ ] LOOM-0029 — Nothing regenerates environment scaffolding after a topology change `status:open`
      `/scaffold-environments` never overwrites — correct on first adoption, and
      a gap over time. Every artifact it writes encodes the topology detected at
      scaffold time: the CI guard's allowed-head regex, the checklist's branch
      table, the branch-base check's mode. Add a `staging` branch, or make the
      integration branch the repository default, and all three now describe an
      arrangement that no longer exists — while still passing, still looking
      authoritative, and still carrying the scaffolder's marker.
      Partial mitigation shipped: the generated `check-branch-base.sh` notices
      that `origin/HEAD` no longer matches the mode it was built for and says so.
      Nothing else does; the checklist and CI guard have no equivalent.
      Each obvious answer has a cost: a `--check` mode that fails closed on drift
      (a new gate to maintain, and it must not block anyone's CI); a
      `--regenerate` that rewrites marker-carrying files (breaks the
      never-overwrite guarantee that makes the tool safe to run); or a stamped
      topology fingerprint compared on each `--plan` (cheap, advisory, and only
      seen by someone already running the command).

- [ ] LOOM-0033 — Teach the backlog tooling to see VISION threads `status:open`
      Neither `lint-backlog.sh` nor `build-backlog-index.sh` reads `VISION.md`,
      so nothing links a thread to the items it spawned and nothing flags a
      thread that has never been audited. The VISION #9-#18 audit (LOOM-0016)
      had to be run by hand, and three threads turned out to be worse than
      recorded precisely because nobody was checking.
      A `vision:#N` tag on the item line plus a lint warning for an unaudited
      thread would close the remaining half of VISION thread #18. Deferred, not
      rejected: it adds a source the collector must parse for a benefit only one
      reader has so far, and `backlog.md` already draws the line that threads are
      DIRECTION and items are WORK — a tag must not blur it.

- [x] LOOM-0034 — Retire VISION thread #17 at the next Open Threads rewrite `status:done`
      Thread #17 (separate tool registration from exposure) is marked STALE as of
      2026-08-24: the runtime now ships deferred tools plus `ToolSearch`, which is
      registration without exposure, in the host. Building our own would be
      reimplementing what the harness deliberately rides on.
      What survives is small — whether swarm and team worker briefs should mention
      tool loading at all — and belongs in the domain-brief registry rather than
      carried as a strategic thread. Deferred because retiring a thread is a
      VISION edit and should happen when that section is next revised, not as a
      drive-by.

### Test suite defects

- [x] LOOM-0038 — Fix three known-false assertions in the test suite — two are false greens, one silently drops 91 assertions `status:done`
      RESOLVED 2026-09-02. Defects 1 and 2 fixed in
      `tests/contract/test_environment_scaffolding.sh`: the `|| true` assertion
      now actually inspects the reason line following each `[SKIP ]` badge, and
      the hash comparison routes through the same `shasum`/`sha256sum` fallback
      `build-backlog-index.sh` already uses, with non-empty guards on all six
      assertions. The false green was PROVEN closed by running against a PATH
      lacking both tools: all six flip from pass to FAIL and the suite exit code
      goes 0 -> 1.
      Defect 3 was ALREADY FIXED and this item was stale on that point. Commit
      `4d88048` (which lands after this item's `66b2e1b` snapshot) added the
      labelled `Total:|Passed:|Failed:` fallback to `parse_results()` and the
      `UNPARSED_SUITES` fail-closed exit gate. Verified rather than assumed: all
      52 suites were run through the real `parse_results()` and 0 are unparsed.
      `run_all_tests.sh` was NOT modified.
      **Found during the v6.5.0 release (2026-08-25) and deliberately left**
      because a release PR was in flight and none of them is a product defect.
      All three are verified against `dev-main` at `66b2e1b`; do not re-derive.
      1. **An assertion that can never fail.**
         `tests/contract/test_environment_scaffolding.sh:182-183` — the
         "every skip states a reason" assertion ends in `|| true`, so its
         expression is unconditionally true. It has never tested anything.
      2. **A false green over six assertions.**
         The same file's `treehash()` (`:76-81`) runs `shasum -a 256` with
         `2>/dev/null` on the per-file hash and a bare `shasum` on the roll-up.
         On a host without `shasum` both sides yield the **empty string**, so the
         six "tree is byte-identical" assertions compare empty to empty and
         **pass**. A missing tool must fail the assertion, not empty it — assert
         the hash is non-empty first, and use the same `shasum`/`sha256sum`
         fallback the backlog collector already uses.
      3. **91 assertions count as zero.**
         `tests/run_all_tests.sh:38` parses a suite's summary with
         `grep -E "Results:|pass.*fail"`, but
         `test_environment_scaffolding.sh:411` prints
         `Total: N | Passed: N | Failed: N | Skipped: N`. No match, so the
         fallback at `:49-52` finds no `^ℹ pass` line either and the suite
         contributes **0** to the headline totals. Either the suite emits a
         `Results:` line or the aggregator learns this format — and the
         aggregator should treat a suite that emits **no parseable summary** as
         a failure rather than a zero.
      All three are instances of the same pattern — a check whose stated
      precondition is not its real precondition — which is worth reading before
      the next release, not just fixing here.

### Workflow packs

- [ ] LOOM-0039 — Direction: restore the MULTI-command SDD (`/specify`, `/plan`, `/tasks`) and retire the merged `/specification` `status:open`
      **A direction decision awaiting a plan — not a task ready to execute.**
      Do not start implementing off this item; it needs a plan first.
      **Stated by the maintainer on 2026-08-25:** the demand is for the *three*
      SDD commands, not the merged one. `/specification` is the thing that was
      intended to be removed — which inverts what the v5.1.0 consolidation
      (commit `7b6bb69`) actually did when it merged `/specify` + `/plan` +
      `/tasks` into `/specification` and deleted the three skills.
      **There is a starting point — this is not archaeology.** This cycle's
      repair work already recovered the three phases' logic inline into
      `plugins/sdd-specification/skills/unified-specification/SKILL.md` from
      `7b6bb69^`. That recovered material *is* the substance the three separate
      commands need; the work is splitting and re-surfacing it, not
      reconstructing it from a deleted commit.
      **What a plan has to settle**, at minimum: whether the three commands are
      independently invocable or a phased sequence with state between them; what
      happens to `/specification` (removed, or kept as an alias that runs all
      three); the plugin's identity, since `sdd-specification` is named for the
      merged command; and the routing surfaces that will go stale on the rename —
      which is the same class of debt LOOM-0036 is about.

---
- [x] LOOM-0043 — Make the uninstall procedure's delete list safe for a file the adopter has since made theirs `status:done`
      Filed 2026-08-28, from the adopt smoke test's second full run. Two
      INDEPENDENT adversarial reviewers (a Fable advisor and `codex exec`, run
      without sight of each other) converged on the same residual: after the
      D1/D2/B2 fixes landed, `uninstall.remove.files` is still an unconditional
      delete list, and the receipt records **no per-file digest** for ordinary
      created files — only merge targets get one (`lib/fsops.js:160`). So the
      procedure cannot mechanically tell an untouched installed file from one
      the adopter has since edited and made their own. The function's own
      comment already concedes the case (`lib/apply.js` ~282: "by the time
      anyone uninstalls, `.logic-loom/memory/constitution.md` may carry their
      amendments"), and the emitted "READ THE LIST FIRST" warning asks a human
      to notice — which a script does not.
      Remedy both reviewers proposed independently: record `sha256` per written
      file at install time, and state the predicate in step 1 — delete only if
      the digest still matches; a mismatch means the file is yours now. That
      converts a prose warning a script ignores into a check a script can run.
      Cost is hashing ~400 small files at install, negligible.
      SHIPPED 2026-08-28. All four parts landed, plus four defects found in
      review of the fix itself (see the commit). The receipt schema was NOT
      bumped — verified by running it: an unrecognized schema makes the receipt
      look like a foreign file at that path, a blocking precondition, and
      re-apply REFUSES with exit 1 for every existing adopter. Fields are
      additive within @1. The confirmed paths ARE closed and verified (merge targets
      and the settings sidecar excluded from the delete list; directories split
      into `dirsIfEmpty` with non-recursive `rmdir`).
      Also in scope, same reviewers, lower severity:
      - Removal paths are relative with no anchor to the receipt's repo root; a
        script run from the wrong cwd deletes matching paths elsewhere. The root
        IS known at write time (`lib/apply.js:400`) and is simply not carried
        into the instructions.
      - The settings sidecar records canonical JSON values, not identities, so
        an adopter who later adds a hook group canonically identical to one of
        ours could have their copy removed too. Needs stated cardinality
        semantics ("remove exactly one occurrence per recorded entry").
      - The `.gitignore` step branches on whether the file was absent, empty, or
        non-empty before the merge — a fact the receipt does not record, so a
        later agent cannot reliably pick the branch.

- [x] LOOM-0044 — Degraded-parse mode is restrictive for agent_id but still permissive for the other fields `status:done`
      RESOLVED 2026-09-02 for the scope as filed; the non-empty mis-extraction it
      already named as known-residual is carried as LOOM-0058. The EMPTY case is closed in both hooks: an
      unreadable `file_path` / `command` / target no longer reaches an explicit
      `allow`. A subagent is denied; the main agent is asked. 8 regression
      assertions in `tests/contract/test_governance_hooks.sh`, including two
      ANTI-LOCKOUT cases proving a readable harmless command still allows on a
      degraded host — the risk of this change was making a degraded host unusable.
      NOT closed: a wrongly-extracted NON-EMPTY value from the grep rung is still
      trusted, and is arguably more dangerous now that the empty case looks
      handled. Raised by external adversarial review (Codex, 2026-09-02) and
      carried forward as LOOM-0058, not silently dropped. Recorded as residual #7
      in `.docs/architecture/governance-threat-model.md`.

- [x] LOOM-0067 — `constitution.md` states two enforcement facts that the shipped hooks contradict `status:done`
      RESOLVED 2026-09-08. constitution.md Principle VI block and both
      enforcement bullets corrected; CLAUDE.md:845 corrected. Verified no
      remaining "forces approval on git mutations" or "ALL git commands require
      explicit user approval" in CLAUDE.md, constitution.md or AGENTS.md.
      Filed 2026-09-04 from the codex cross-check; VERIFIED here. This is the
      single best find of that round and NEITHER the 17-agent audit nor my own
      re-verification surfaced it.
      `.logic-loom/memory/constitution.md:161` states `subagent-git-guard.sh`
      "denies ALL git from subagents", and that `git-safety-gate.sh` makes "git
      mutations force an approval prompt". Both are false against shipped
      behaviour: a subagent gets an allowlisted read-only subset (probed: `git
      status` returns allow for a subagent), and a main-agent `git commit`
      returns allow because `gate-policy.conf` sets `git.commit = silent`.
      Severity is raised by WHICH document it is. CLAUDE.md and AGENTS.md are
      already correct on both points; the constitution — the normative one, the
      one the harness tells every agent to read first — is the stale copy. That
      inverts the intended authority order.
      BROADER THAN FIRST FILED (Antigravity cross-check, verified): it is not one
      line. `constitution.md:109-110` states "CRITICAL: NO autonomous Git
      operations / ALL git commands require explicit user approval", and
      `CLAUDE.md:845` states `git-safety-gate.sh` "forces approval on git
      mutations". Both are live and both are false for commit/add/checkout.
      THIS ALSO CORRECTS ME. Earlier that day I disproved the audit's
      CLAUDE.md-contradiction finding and attributed it wholly to a stale
      worktree. I was right about `CLAUDE.md:100` — which is correct and says
      the opposite — but wrong to dismiss the underlying claim. The claim has a
      LIVE basis in the two sites above. Both external reviewers pushed back on
      that dismissal independently; they were right and my retraction
      over-reached.
      Fix: correct both bullets, and add a contract test pinning the
      constitution's enforcement claims to the verdict library's actual verdicts
      so the two cannot drift again.

- [x] LOOM-0068 — The payload manifest's header says nothing reads it; the installer reads it `status:done`
      RESOLVED 2026-09-08. Header now states the installer reads the manifest
      at plan and apply time and names the three consuming files.
      Filed 2026-09-04. Found because an external reviewer BELIEVED the header
      and used it to argue a real finding away.
      `packaging/adopt/payload-manifest.txt:2` calls itself "(PROPOSAL, not a
      settled decision)" and `:10-12` states "Nothing reads it yet — the
      installer is not written. tests/contract/test_adopt_payload_manifest.sh is
      the only current consumer."
      Both sentences are now false. `packaging/adopt/lib/fsops.js:119` reports
      paths "excluded by payload-manifest.txt", `packaging/adopt/bin/logicloom.js:96`
      exposes `--manifest <file>` defaulting to it, and running the planner
      produces a plan derived from it.
      Impact is not cosmetic: the file is the arbiter of what every adopter
      receives, and its header tells a reader it is inert. It caused a cross-check
      to attempt to strike a valid finding (LOOM-0060). Same defect class as #81 —
      a shipped document asserting something untrue about the code — except here
      the document is describing itself.
      Fix: rewrite the header to state that the installer consumes it and that
      editing it changes what adopters receive.

- [x] LOOM-0070 — The governance contract test has ZERO verb-based Bash assertions, which is why every bypass went unnoticed `status:done`
      RESOLVED 2026-09-08. Table-driven block added: 12 verbs x 6 path
      spellings x 2 agent kinds, plus non-protected-path and read-only rows to
      catch false positives. Written BEFORE the fix and failed 124/253 on the
      then-current code, which is what defined the fix.
      Filed 2026-09-04 from the Antigravity cross-check; VERIFIED. This is the
      root cause behind LOOM-0059 and LOOM-0069, and it should be fixed first.
      `tests/contract/test_governance_hooks.sh` has exactly one Bash-mutation
      assertion for the governance surface: `echo x > .claude/settings.json` — a
      REDIRECT. A grep for verb-based mutation assertions (`rm`/`mv`/`cp`/`tee`/
      `install`/`ln` as the command word) returns 0.
      So the suite pins the one mechanism the implementation happens to use, and
      asserts nothing about the CLASS "a subagent must not modify a governance
      file by any means". Every bypass found this week — cp, ln, patch, rsync,
      `cd` then rm, `bash -c`, `./` — sits in the space that test does not touch,
      and all of them passed CI green.
      Fix before either code fix: a table-driven test over verbs x path
      spellings x agent kind, so a new evasion class fails CI rather than waiting
      for an external reviewer to notice.

- [x] LOOM-0072 — The preflight hook called GNU `timeout` unconditionally, silently emptying memory on stock macOS `status:done`
      FIXED 2026-09-08, found during the LOOM-0063 review.
      `governance-preflight.sh:259` ran
      `timeout ... bash "$MEMORY_SEARCH" ... || echo ""`. `timeout` is GNU
      coreutils and stock macOS ships no equivalent, so the call exited 127 and
      the trailing `|| echo ""` swallowed it into an empty string —
      indistinguishable from "no memory matched". Every adopter on a clean Mac
      lost memory retrieval and got no signal at all.
      Now resolves `timeout`, then `gtimeout`, and otherwise runs UNBOUNDED
      rather than not at all: the hook is advisory and never blocks, so a slow
      search costs a pause while a silent empty result costs the whole feature.
      Proven: with a PATH lacking GNU timeout the search returned 1 byte before
      and 1912 bytes after; the hook's injected context went 1 -> 1324 bytes.

- [ ] LOOM-0071 — Consider replacing shell-parsing in the governance guard with path-based enforcement `status:open`
      Filed 2026-09-04. Both external reviewers converged on this independently,
      which is the reason to record it rather than keep patching.
      Codex: collapse the individual findings into one machine-readable
      governance contract that hooks, policy config, payload and docs are all
      tested against.
      Antigravity: "replace heuristic Bash-verb parsing in
      protect-governance-files.sh with path-based/OS-sandbox constraints instead
      of parsing shell syntax."
      The evidence for it is this week's pattern: LOOM-0044 and LOOM-0058 already
      concluded the git tokenizer cannot be made correct by adding cases, and
      LOOM-0059/0069 show the same for the governance guard. Every fix so far has
      been another case in a list, and each list has been beaten within days.
      NOT a decision to take casually — it is a rewrite of the floor, and the
      floor currently works for the cases it knows. Recording the convergence and
      the argument; the call is the maintainer's.
      **2026-09-17:** Function hooks / Mods (LOOM-0074) were evaluated as a
      possible mechanism for this and do NOT close it — see LOOM-0074 for why.
      The host's built-in Bash sandbox is now being evaluated as the remaining
      structural option; a separate research capture on that evaluation will
      land in `.cortex/raw/research/`.
      **2026-09-17 (research capture):** verdict is to adopt Claude Code's
      built-in Bash sandbox (Seatbelt/bubblewrap) as a SECOND structural layer
      UNDER the existing string-parsing hook, not as its replacement. Why: it
      closes the residual-#8 Bash-indirection bypasses (`eval`, `$VAR`
      expansion, `xargs`, `find -delete`, interpreter indirection, etc.) by
      OS-level enforcement on the mutating syscall itself, regardless of how the
      command string is spelled. Limits, stated plainly: it is Bash-only, so
      `Edit`/`Write` tool calls still need the existing hook; it cannot express
      the subagent-deny/main-agent-ask asymmetry the current hook provides; and
      a project-shipped sandbox block in `.claude/settings.json` is a DEFAULT a
      developer's own `settings.local.json` can override, not an enforced
      floor. Next step: a spike branch with a contract test that asserts file
      BYTES/inode state after each bypass attempt, not exit codes — the capture
      found `find -delete` returns exit 0 even when the delete was actually
      denied by the sandbox, so exit-code-only assertions would be a false
      negative. Both Codex and Antigravity (external CLI reviewers) were
      consulted as part of this research and their findings are recorded in the
      capture. Full detail: `.cortex/raw/research/2026-09-17-loom-0071-bash-sandbox.md`.

- [ ] LOOM-0073 — Jev (TypeSafe AI "System One" typed-decision model) as escalation router or finding triager `status:open`
      Parked 2026-09-17. Rejected as a control-flow router:
      `.logic-loom/config/models.conf` states external models never make a
      control-flow decision, and rung/escalation selection is one. The one
      independent benchmark found (github.com/anisselbd/jev-phishing-bench — a
      single third-party repo, not peer-reviewed) placed it below Claude Haiku
      4.5 on both accuracy (62.6% vs 81.3%) and calibration error (0.154 vs
      0.097). It also cannot triage findings the way `/cross-check` does because
      it has no file access.
      Reopen triggers (both required): a self-serve API key exists, AND a
      published independent calibration result on a non-synthetic task.

- [ ] LOOM-0074 — Function hooks / Mods (anthropics/claude-code#91870) as a governance mechanism `status:open`
      Parked 2026-09-17. On claude 2.1.252, a plugin-declared hooks module
      validates green and never executes, while the same plugin's shell hook
      does. It would also NOT close LOOM-0071: Bash still arrives at the guard
      as one opaque command string, so `eval`, `$VAR`, `xargs`, and
      `find -delete` indirection all arrive identical to a hooks module the same
      way they do to the current shell-parsing guard.
      Reopen trigger: a hooks module demonstrably executes on an installed
      version AND the feature appears in the public changelog.

- [x] LOOM-0075 — update-loom Phase 0 carry-over: three medium edge cases and one low from the final Codex review `status:done`
      Filed 2026-10-21. None of these lose customer work. All in
      `plugins/loom-maintenance/scripts/update-loom.sh`.
      (a) Medium — a kill during `cg_lock`'s chmod can leave `state/mine` read-only: `CG_LOCKED` is set after both chmods, and recording/restoring mode errors are ignored (~1461-1497).
      (b) Medium — a partial marker deletion can remove `staged` but leave `stage.info` while reporting both kept, so a retry fails (~3521).
      (c) Medium — a landed `--finish` ignores `fi_rdfail`, so a tag-only git read failure can report `result=applied` with an empty tag and clear state (~3739).
      (d) Low — the early-exit trap's `command -v cg_unlock` guard can match an unrelated executable named `cg_unlock` on PATH (~71).
      Detail: `features/update-loom/exploration/design.md` § Build status.
      fixed 2026-10-24: cg_lock marks before chmod and records modes first; fu_clear_state ordered deletes; --finish fails closed on any record-read failure; CG_READY flag instead of command -v

- [ ] LOOM-0061 — The dangerous-command guard fails OPEN with a bare `allow` that is indistinguishable from a healthy one `status:open`
      Filed 2026-09-04, verified by reading the shipped code rather than probing
      (the probe would have required moving a live governance library).
      `guard-dangerous-commands.sh:27-30` defines `fail_open()`, which emits a
      decision carrying NO `permissionDecisionReason` — byte-identical to a
      normal allow. It is reached on three paths at `:55-62`: the policy library
      missing, `source` failing, and `validate_tool_call` undefined.
      The same file is internally inconsistent about this: its jq-missing path
      emits `ask` WITH a stated reason. So one degradation is loud and fails
      safe, three are silent and fail open, in one script.
      Cheap fix: give the three fail-open paths a reason string so a degraded
      allow is distinguishable in the transcript. Whether they should instead
      fail to `ask` is a separate, larger call — a dangerous-command guard that
      cannot evaluate arguably should not authorize, but that risks the same
      lockout tradeoff adjudicated in LOOM-0044/0058.

- [x] LOOM-0062 — Delete `.logic-loom/lib/parallel.sh`; it contradicts a stated invariant and nothing calls it `status:done`
      RESOLVED 2026-09-08. Deleted after re-verifying zero callers outside the
      stale worktree; the two doc examples now cite `.logic-loom/lib/logging.sh`.
      Filed 2026-09-04, verified. 345 lines implementing a background-process
      manager with a shared state directory, while CLAUDE.md Pillar 2 states
      there is "no process manager, no shared swarm-state file". The repo's own
      memory flagged it in June.
      Confirmed dead: nothing sources or executes it anywhere in the tree. The
      three surviving references are prose — a `/graph query` example in
      `commands/graph.md:61` and two graph-bridge entity samples in
      `project-graph/SKILL.md:57-58`. Those example strings need updating with
      the deletion, or the graph freshness gate will cite a path that is gone.

- [x] LOOM-0063 — Memory retrieval never searches `.cortex/wiki/`, so distilled decisions are unreachable `status:done`
      RESOLVED 2026-09-08. `.cortex/wiki/` added to the searched set in both
      backends, proven with a marker token found by each and then removed. Score
      saturation at keyword-backend.sh:171 confirmed in code but left alone.
      Filed 2026-09-04, verified: zero references to `brain/wiki` in either
      backend (`plugins/loom-memory/lib/keyword-backend.sh`,
      `plugins/loom-memory/lib/bm25-search.sh`).
      `/distill` promotes captures into cited `.cortex/wiki/` pages, and nothing
      on the automatic retrieval path ever reads them — the distillation pass
      writes to a shelf no query touches. The workflow also reports that scores
      saturate at 1.0 so `.docs/` hits fill every slot, and that the keyword path
      depends on GNU `timeout`, which stock macOS does not ship (silent empty
      result); both are plausible and were NOT independently verified here.
      Fix is a direction, not a one-liner: add `.cortex/wiki/` to the searched set
      in both backends and break score ties by recency.

- [x] LOOM-0064 — A stale 1,180-file git worktree inside `.claude/` silently contaminates every grep-based audit `status:done`
      RESOLVED 2026-09-17. Inventoried before removal: clean (no uncommitted
      changes), 0 commits not present on dev-main, and its HEAD is a strict
      ancestor of dev-main. Removed via `git worktree remove`. Its branch
      `worktree-upstream-contribution-review` was KEPT, not deleted — the
      unpushed-work concern below is resolved by keeping the branch, not by
      deleting it.
      Filed 2026-09-04. NOT a workflow finding — found while disproving one.
      `.claude/worktrees/upstream-contribution-review` (commit `9b07d9d`, branch
      `worktree-upstream-contribution-review`) is gitignored, so it never appears
      in `git status`, but it is fully present on disk where every `grep -r`,
      `find` and agent read reaches it. It holds an OLDER copy of the whole repo.
      It produced false readings for me three times in one session: nine live git
      policy patterns (the live file has two), a CLAUDE.md claiming every commit
      prompts (live line 100 says the opposite), and a matching stale
      branching-strategy-policy.
      CAUSATION IS UNPROVEN, and both external reviewers said so independently.
      That the workflow's §3.4 matches the worktree's stale text is consistent
      with contamination but does not establish it — the agents' executed
      commands were not captured, so the path they read is not in evidence. The
      claim here is therefore: this worktree demonstrably corrupts repo-wide
      reads, and it is a plausible but unproven explanation for that specific
      audit finding. Do not cite it as the settled cause.
      Separately, and this is what makes it worth an item at all: the audit's
      underlying claim turned out to have a LIVE basis anyway — see LOOM-0067.
      Options: move it outside the repo, or teach the audit paths to exclude it.
      It holds an unpushed branch with real work, so it is a maintainer decision,
      not a cleanup. Until then, every repo-wide audit must exclude that path
      explicitly and say so.

- [x] LOOM-0065 — `VISION.md` header is two minor versions stale `status:done`
      RESOLVED 2026-09-08. Header bumped to v6.6.2 / 2026-09-08. Threads #2
      and #5 verified done against the tree before being marked resolved. No new
      threads added — that is a maintainer call.
      Filed 2026-09-04, verified: `VISION.md:18-19` states framework state
      v6.4.1 / last updated 2026-08-24, against `package.json` 6.6.2 and roughly
      forty commits since. The workflow also reports Threads #2 and #5 listed as
      open but actually closed, and the whole npm distribution track
      (`npx logicloom init`, `publish-adopt.yml`, ~15 commits) absent from Recent
      Shifts — plausible, spot-checked only.
      The document sets its own maintenance contract at `VISION.md:511-512`, so
      this is a contract it is breaking rather than mere drift. Either bring it
      current, or declare explicitly that the backlog is the live list and VISION
      records direction only.

- [x] LOOM-0066 — `git_operations` is a dead policy section that reads as governance `status:done`
      RESOLVED 2026-09-08. Section kept (policy.sh iterates it) but the
      description now states git approval is owned by git-safety-gate.sh via
      gate-policy.conf and that the section is intentionally empty.
      Filed 2026-09-04, verified. `.claude/policies/tool-restrictions.json`
      declares a `git_operations` section with
      `"description": "Git operations requiring user approval (Constitutional
      Principle VI)"` and `"action": "require_approval"` — and
      `"patterns": []`. `policy.sh:145` DOES iterate the section, so the wiring
      is fine; there is simply nothing in it.
      Consequence: `validate_tool_call` returns "allowed" for `git commit`,
      `git merge` and `git push --force`.
      RATIONALE CORRECTED (Antigravity cross-check). I first wrote that this is
      "harmless because git-safety-gate.sh gates those". That is wrong for
      `git commit` specifically: `gate-policy.conf` sets `git.commit = silent`,
      so nothing prompts for it — by design. The accurate framing is the
      reviewer's: this is a DEAD STUB, not a missing safety guarantee. `push`,
      `merge` and `rebase` are genuinely covered by git-safety-gate; `commit` is
      deliberately silent; the empty section removes nothing.
      What survives is narrower and still real: the section's `description` and
      `action: require_approval` assert an enforcement that does not exist, which
      is the shipped-path defect class. LOW priority — reword or delete.
      Fix: delete the section, or add a comment stating that git approval is
      owned by `git-safety-gate.sh` and this section is intentionally empty.
      Also note this file is NOT on the protected-path list — a subagent may edit
      the policy that drives the dangerous-command guard. Worth its own decision.

- [ ] LOOM-0058 — Stop making security decisions from the grep rung; treat "no structured parser" as hook health `status:open`
      Filed 2026-09-02 from the external adversarial review of LOOM-0044 (Codex,
      read-only sandbox). Its strongest finding: patching only the EMPTY
      extraction adds complexity and lockout risk while leaving the exploitable
      path open, and risks false confidence. The grep rung keys on the LAST
      dot-segment, so `.tool_input.command` aliases a nested `.foo.command`; a
      wrongly-extracted NON-EMPTY value is authorized at face value.
      Also flagged: `have_structured_parser` is the wrong trust boundary — it
      asserts a BINARY EXISTS, not that this payload parsed or that this field
      resolved unambiguously. Malformed JSON, a wrong type, or an invocation
      failure all collapse to "empty" with jq installed.
      Proposed direction: per-extraction status (`VALID` / `ABSENT` /
      `INVALID_PAYLOAD` / `WRONG_TYPE` / `PARSER_UNAVAILABLE`), where only
      structured parsing can yield a trusted `VALID` or `ABSENT`, and anything
      else fails closed by caller role. Surface parser absence as ONE actionable
      hook-health failure naming the remediation, not as routine `ask` prompts —
      repeated approval prompts for an infrastructure fault train blind approval
      and weaken every other gate.
      DECISION REQUIRED BEFORE BUILDING: this can make a host lacking both `jq`
      and `python3` unable to run governed operations at all. The adopt README
      shipped with the npm package already states that one of them is a
      session-time requirement and that without either "some guards cannot read
      what they are guarding" — that is the ground to stand on. But it converts a
      documented soft failure into a hard one, and that is a maintainer call, not
      an implementation detail.
      Filed 2026-08-28, from the external review of the fail-open fix (LOOM-0043
      sibling work, commit that added the grep rung to `subagent-git-guard.sh`
      and `protect-governance-files.sh`).
      What IS fixed and tested: with neither `jq` nor `python3` on PATH, both
      hooks now extract `agent_id` via a raw-text grep rung and pick the
      RESTRICTIVE default when no structured parser exists. A subagent `git
      push` and a subagent write to a governance file both deny identically on a
      full and a stripped PATH; a main agent is not falsely caught. Regression
      test in `tests/contract/test_governance_hooks.sh`, mutation-verified.
      What is NOT fixed, per external review: the restrictive default covers
      `agent_id` only. In `protect-governance-files.sh` an empty or
      wrongly-extracted `tool_name`, `file_path`, `notebook_path`, or Bash
      `command` still reaches an explicit `allow` (~line 155); in
      `subagent-git-guard.sh` an empty command does not look like git or gh and
      so is permitted. So a degraded parse is restrictive about WHO is calling
      but not yet about WHAT they are doing.
      The grep rung is also a string gate on JSON, inheriting the limits the
      sibling `git-safety-gate.sh` already had: not path-aware (it keys on the
      last dot-segment, so `.tool_input.command` and a nested `.foo.command`
      alias), and unproven against escaped quotes inside string values and
      duplicate keys. Multi-line/pretty-printed payloads and the `agent_type`
      -without-`agent_id` case WERE raised and are now covered by tests.
      This is the known-residual class already documented in
      `.docs/architecture/governance-threat-model.md` (a porous floor, not a
      sandbox) — the fix would be to track parse success explicitly and treat
      "parser present but parse failed" differently from "field genuinely
      absent", rather than to keep widening a text match.
      NOT done in this pass deliberately: the confirmed hole (silent fail-open
      of the whole floor on a slim container) is closed, and the remaining items
      need a parse-state redesign rather than another grep.
- [x] LOOM-0045 — logicloom@6.6.0 on npm was built locally, not by CI, and is two files short `status:done`
      Filed 2026-08-29, at first publication. Not a defect in the release; a
      consequence of bootstrapping the name by hand.
      npm has no name-reservation mechanism and npm's trusted-publisher settings
      page needs the package to exist before it can be configured, so the FIRST
      publish of `logicloom` had to be a manual one. The tarball published was
      the one built and verified locally, which carries 276 payload files. CI's
      own assembly of the same tag produces 278 — verified in the publish-adopt
      run for v6.6.0, whose assembly step succeeded and whose completeness gate
      passed.
      The two files are `plugins/loom-memory/{recall,working}/.gitkeep`. The
      local repro dropped them because it re-initialised a git repo over the
      extracted tag tree and then used `git ls-files`, which honours that tree's
      own `.gitignore` — the same rules that make those paths invisible to
      `git status`, already documented in the adopt smoke-test brief. CI checks
      the tag out directly and sees all 383 tracked files.
      IMPACT: none that persists. `_retention_ensure_dirs` in
      `plugins/loom-memory/lib/retention.sh` does `mkdir -p` and recreates the
      `.gitkeep` files on first use. Verified against the registry install:
      retention.sh exits 0 and constitutional-check passes.
      CLOSED 2026-08-31 by logicloom@6.6.1, the first release published by CI
      through the configured npm trusted publisher. Its payload carries 281
      files including both .gitkeep paths and AGENTS.md; verified from the
      registry with `npx logicloom`: applyReady, both applies exit 0, harness
      check passes, the floor denies a subagent push, customer files untouched.
      6.6.0 stays as published — npm refuses an overwrite, and the difference
      was two placeholders the harness recreates on first use.

- [x] LOOM-0076 — An adopted copy whose only usable receipt run is update-bootstrap gets no harness updates `status:done`
      Raised 2026-10-23. `update-bootstrap` records `only: [updater]`; the engine's
      `group_installed` then finds no `harness` group, so every harness path is skipped
      as adopter-owned. Fix: `group_installed` treats `updater` and `harness` as
      overlapping (updater is a subset of harness), and the engine's built-in map
      heredoc (`ul_default_map`) is regenerated to match `update-channels.conf`.
      PROTECTED-FILE CHANGE: `plugins/loom-maintenance/scripts/update-loom.sh` is on
      the protected list. The channel-map generator deliberately emits no `updater`
      rows (a longest-prefix single group would make every existing adopter skip the
      engine's own files), so the generator needs no change.
      fixed 2026-10-24: bundle_member — an updater receipt makes BUNDLE.sha256-listed harness-group paths installed; other groups and non-bundle paths stay adopter-owned; built-in map comments refreshed

- [x] LOOM-0077 — update-loom engine: four pre-existing minor items from the Phase 3 and Phase 4 reviews `status:done`
      Filed 2026-10-24. None lose customer work; all in
      `plugins/loom-maintenance/scripts/update-loom.sh` (protected file).
      (i) A forced unlock after SIGKILL (also via `--status` heal_stale) runs `chmod -R u+w state/mine`, making a deliberately read-only backup writable. Fix: persist the modes list under `state/` before the baseline so the forced path restores exactly (~:834, :1573-1580, :2442).
      (ii) A landed staged commit whose `.applied` record is genuinely absent is stuck: `--finish` refuses, `--abandon` refuses landed, `--undo` needs an id. Give an escape hatch and name it in the note (~:3858, :3481).
      (iii) `staged` absent with `stage.info` present leaves `stage.info` orphaned (`--abandon` prints nothing-staged). Clean it (~:3470-3490).
      (iv) Added 2026-10-26 (Phase 4 review): every update appends a fresh `declined` ledger row per snoozed note (same blob, new upstream sha and date), so the ledger grows N rows per run. Dedupe, or skip a snoozed note whose last row is already `declined` with the same blob (`stg_ledger_rows` / `stg_ledger_emit`).
      fixed 2026-10-28: (i) cg_lock persists state/lock-modes before any chmod and a forced unlock restores exactly that list (with none it warns, no blanket chmod); (ii) --finish --no-record clears a landed staged commit whose record is genuinely absent (checks skipped, said so); (iii) --abandon and heal_stale remove an orphan stage.info (cleaned=stage.info); (iv) stg_ledger_emit skips a repeat declined row with the same blob


## Provenance

**Minting history for BOTH streams lives here.** The 2026-08-24 split moved 16
items to `.logic-loom/memory/todos.md` and kept 13 here; every id, title and body
crossed verbatim and no id changed. The mapping below therefore names ids that
now live in either file — which is the point of one shared id space.

Items LOOM-0001 … LOOM-0016 were migrated on 2026-08-20 from
`.docs/reports/backlog-2026-08-13.md` § "Open after this pass" (items A–K), which
is now a historical record of that session. LOOM-0017 was minted here.

LOOM-0018 … LOOM-0021 were minted on 2026-08-20 from a cross-provider design
review of the published backlog-index contract. They are the review's
recommendations that were **deliberately not built** — see § *Backlog schema —
deferred, not rejected* for why each was held. The review's other findings were
implemented in the same pass (fatal duplicate/malformed handling in the
collector, the `external:` blocker form, the completed grammar, the schema
compatibility rules, and the `id_prefix` immutability statement). LOOM-0022 came
from the same review, was promoted into active work, and is `done` in `todos.md`.

Mapping from the original letters, for anyone reading the old report:

| Report item | Backlog ids | Now in |
|---|---|---|
| A — §3.2 sign-off | LOOM-0001 | todos |
| B — amendments not injected | LOOM-0002 | todos |
| C — hook noise reduction | LOOM-0003 | todos |
| D — archive marketplace repo | LOOM-0004 | todos |
| E — plugin externalization | LOOM-0005 | backlog |
| F — `/promote` collision | LOOM-0006 | backlog |
| G — VISION threads still open | LOOM-0007, LOOM-0008, LOOM-0009, LOOM-0010, LOOM-0016 | todos, except LOOM-0008 (backlog) |
| H — preflight anti-pattern | LOOM-0011 | todos |
| I — manifest drift | LOOM-0012 | backlog |
| J — constitutional-check residual | LOOM-0013 | backlog |
| K — dead code left deliberately | LOOM-0014, LOOM-0015 | todos |

LOOM-0028 and LOOM-0029 were minted on 2026-08-24 while building
`/scaffold-environments` for LOOM-0025 — the two things that work deliberately
did not do: non-GitHub CI providers, and regeneration after a topology change.

LOOM-0024 … LOOM-0027 were minted on 2026-08-22 while writing
`.docs/policies/environment-promotion-policy.md` — the portable
environment-promotion methodology. They are the work that policy surfaced and
deliberately did not do: the harness's own worktree-base guard, the opt-in
scaffolding a customer would adopt, the missing typed-phrase confirmation in
`/promote`, and whether this repository's own release line belongs in
`environments.conf`.

LOOM-0037 … LOOM-0039 were minted on 2026-08-25, immediately after the v6.5.0
release, from what that release day surfaced and deliberately did not fix: the
Actions-authored release PR that arrives with zero checks, three known-false
assertions in the test suite, and the maintainer's stated direction that the SDD
pack should go back to three commands. LOOM-0037's filing premise was checked
against the tree, and the check itself turned out to be looking at a different
file than the one that runs; the item now records the resolved answer — a
dispatched workflow executes `main`'s copy, so a fix to it lands one release
late — rather than the original question. The correction is in the item, not in
this section.

**Next id to mint: derived, not stored.** It is (highest id present in
`todos.md` or `backlog.md`) + 1 — today `LOOM-0030`, but do not trust that
sentence over the files. Compute it:

```
./.logic-loom/scripts/bash/lint-backlog.sh --next-id
```

A written-down counter in a two-file stream is wrong the first time someone
appends to the other file, and nothing tells them. The derivation cannot drift
because there is nothing to drift from.


