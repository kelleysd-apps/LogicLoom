# Distillation log

Append-only. **One dated entry per `/distill` run, including a zero-op run.**
Newest first, directly under this heading.

A one-line healthy entry is what makes a later break visible by contrast. The
age of the newest entry — not queue depth — is what says the pass is alive: a
pass that ran and cleared the queue and a pass nobody ever installed over an
empty repo both read zero captures.

Grammar and the four promotion outcomes: `.brain/README.md` and
`plugins/loom-orchestrator/skills/distillation-pass/SKILL.md`.

## 2026-12-07

- run: /distill
- scanned: 2 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-11-30

- run: /distill
- scanned: 2 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-11-23

- run: /distill
- scanned: 2 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-11-16

- run: /distill
- scanned: 2 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-11-09

- run: /distill
- scanned: 2 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-11-02

- run: /distill
- scanned: 2 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-10-26

- run: /distill
- scanned: 2 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-10-19

- run: /distill
- scanned: 2 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-10-12

- run: /distill
- scanned: 2 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-10-05

- run: /distill
- scanned: 2 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-09-29

- run: /distill
- scanned: 2 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-09-28

- run: /distill
- scanned: 2 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-09-21

- run: /distill
- scanned: 2 captures under .brain/raw/ (1 unprocessed)
- promoted: .brain/raw/research/2026-09-17-loom-0071-bash-sandbox.md -> .brain/wiki/concepts/bash-sandbox-structural-layer.md
- result: promoted as a concept page, not a decision — LOOM-0071 is still
  `status:open` in the backlog and no `sandbox` block exists in
  `.claude/settings.json`. The capture's internal disagreement on
  `failIfUnavailable` (external reviewers `true`, author `false`) is carried
  onto the page unresolved for the maintainer; not a cross-source
  contradiction, so no `contradiction:` line.

## 2026-09-14

- run: /distill
- scanned: 1 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-09-07

- run: /distill
- scanned: 1 captures under .brain/raw/ (0 unprocessed)
- result: zero-op

## 2026-08-31

- run: /distill
- scanned: 1 captures under .brain/raw/ (1 unprocessed)
- promoted: .brain/raw/reviews/20260826-153000-memory-backend-default/cross-check-report.md -> .brain/wiki/decisions/memory-backend-default.md
- result: first promotion. `.brain/wiki/` created. The capture self-declares that
  it is a same-lineage design review in `/cross-check` shape and not a
  cross-provider run; that caveat is carried onto the page rather than dropped.

## 2026-08-26

- run: /distill
- scanned: 0 captures under .brain/raw/ (0 unprocessed)
- result: zero-op
- note: first run. `.brain/raw/` holds only its README; no command redirects
  output here yet, so a capture arrives only when a human puts one here. This
  entry exists precisely because it is boring — it is the liveness mark.
