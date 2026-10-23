---
id: preflight-review-depth
title: The per-message preflight names a review depth and finds your memory on a stock Mac
purpose: The UserPromptSubmit preflight hook adds a REVIEW DEPTH step keyed to the Cross-Check Disposition, and its memory search no longer silently returns nothing on macOS, because it resolves timeout, then gtimeout, and otherwise runs the search unbounded instead of not at all.
touches:
  - .claude/hooks/user-prompt-submit/governance-preflight.sh @both
  - .claude/hooks/user-prompt-submit/README.md @both
adds: []
removes: []
requires: []
safety: false
done-when:
  - ".claude/settings.json runs .claude/hooks/user-prompt-submit/governance-preflight.sh on UserPromptSubmit, and the script exists and parses"
  - ".claude/hooks/user-prompt-submit/governance-preflight.sh carries the REVIEW DEPTH step in its strict pre-flight"
  - ".claude/hooks/user-prompt-submit/governance-preflight.sh never calls timeout unconditionally: it falls back to gtimeout, then to an unbounded run"
  - ".claude/hooks/user-prompt-submit/README.md no longer points at the old .claude/skills/governance/governance-preflight/SKILL.md path"
check: preflight-review-depth.check.sh
project-data: false
---

## What changed and why

Every message you send passes through
`.claude/hooks/user-prompt-submit/governance-preflight.sh`, which adds short
guidance and any matching memory to the assistant's context. Two things change.

**A review-depth step.** In strict mode the hook recites a four-step pre-flight.
It now has a fifth step, REVIEW DEPTH: before acting, the assistant names how
hard the work should be checked, and acts on it. Trivial, reversible work is
looked over in place. Work where correctness matters and you invited scrutiny
gets a second look from a different model provider (`/cross-check`, the
cross-provider slot in `/review-team`, or `/plan-review --adversary`), not a
review by the same model of its own output. Irreversible or wide work says so out
loud and gets that second look before deciding.

**Memory on a stock Mac.** The memory search was bounded with `timeout`, a GNU
tool that macOS does not ship. On a clean Mac the call failed, the failure was
swallowed, and the search quietly returned nothing, indistinguishable from "no
memory matched". The hook now uses `timeout` when present, else `gtimeout` (the
Homebrew coreutils name), else runs the search without a bound. The hook is
advisory and never blocks, so a slow search costs a pause, while an empty result
cost every Mac user their memory.

The hook's README now points at the governance skill where it actually lives.

No hook wiring, verdict or permission changes, so this is not a safety note. It
does change a file under `.claude/hooks/`, so it carries a check.

## If you customised the preflight hook

The script is held, and an adapter adds the REVIEW DEPTH step and the timeout
fallback while keeping your own changes. If you had already worked around the
macOS timeout yourself, keep your version and decline this note.

## What a stock file looks like after

The strict pre-flight in `governance-preflight.sh` lists steps 1 to 5, the fifth
starting `5. REVIEW DEPTH:`. The memory search sets `LOOM_TIMEOUT_BIN` from
`command -v timeout`, then `command -v gtimeout`, and runs the search without a
bound when neither exists.
