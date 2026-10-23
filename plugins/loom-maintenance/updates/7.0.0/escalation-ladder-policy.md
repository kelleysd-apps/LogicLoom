---
id: escalation-ladder-policy
title: Escalation ladder ships as project policy
purpose: The harness ships a followed-not-enforced escalation policy (cost plus width, Light to Max, effort follows cost, review once per phase) together with read-only checker, advisor and reviewer worker agents and their model tiers.
touches:
  - .logic-loom/config/models.conf @both
  - .docs/architecture/orchestrator-worker-ladder.md @both
  - tests/contract/test_disposition_tandem.sh @template
adds:
  - .docs/policies/escalation-policy.md @both
  - .claude/agents/advisor.md @both
  - .claude/agents/checker.md @both
  - .claude/agents/reviewer.md @both
requires: []
safety: false
done-when:
  - ".docs/policies/escalation-policy.md names the four rungs Light, Standard, Heavy and Max and states the auth, payment and customer-data case as +3 on top of the cost line"
  - ".claude/agents/checker.md uses the haiku model and has no Write or Edit tool"
  - ".claude/agents/advisor.md and .claude/agents/reviewer.md carry no Write or Edit tool"
  - ".logic-loom/config/models.conf names the checker, advisor and reviewer roles"
check: escalation-ladder-policy.check.sh
project-data: false
---

## What changed and why

Big changes need more checking than small ones, but nothing said how much. This
update adds a short policy, `.docs/policies/escalation-policy.md`: score the work
on what a wrong answer costs and how widely it reaches, and run the rung that
score sets (Light, Standard, Heavy, Max). Effort follows cost, fan-out follows
width, and reviewers run once per phase on the combined diff. It is guidance the
assistant follows, not something a hook enforces, and the policy says so.

Three worker agents arrive with it: a checker (cheap, check-and-report), an
advisor (adversarial second opinion) and a reviewer (phase review). The checker
is Haiku-tier and cannot edit anything; the advisor and reviewer are read-only.
`models.conf` and the worker-ladder page name the new roles.

## What a stock file looks like after

`escalation-policy.md` has the four-rung table and a `+3` line for auth, payment
and customer-data changes, `checker.md` says `model: haiku` and lists no editing
tool, and `models.conf` has `LOOM_MODEL_CHECKER`, `LOOM_MODEL_ADVISOR` and
`LOOM_MODEL_REVIEWER`.
