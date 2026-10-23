#!/usr/bin/env bash
# Subagent Git Guard — PreToolUse hook (Bash matcher), Principle VI hardening.
#
# MUTATING git may ONLY be run by the MAIN agent, acting on a direct user
# request. Subagents (spawned via the Task/Agent tool) must NEVER mutate git — a
# stray `git clean`/`reset` from a subagent is what can silently destroy
# uncommitted work.
#
# §7.3: a subagent MAY run explicitly ALLOWLISTED read-only git (status, log,
# diff, show, branch listing, ...). Read-only exploration is legitimate worker
# behavior and denying it bought nothing. The allowlist lives in
# `loom_git_is_readonly_for_subagent` (.logic-loom/lib/governance-verdicts.sh)
# and is an ALLOWLIST by design — known-safe reads pass, everything else is
# denied — so the failure mode is a loud false POSITIVE, never a silent mutation.
#
# Detection (empirically verified): when a tool call originates from a subagent,
# Claude Code includes an `agent_id` (and `agent_type`) field in the PreToolUse
# stdin JSON. The main agent's calls have NO `agent_id`. So:
#   - agent_id present + non-allowlisted git -> DENY (hard block)
#   - agent_id present + allowlisted read    -> ALLOW
#   - agent_id absent (main agent)    -> ALLOW here; the git-safety-gate hook
#                                        still forces user approval ("ask").
#
# Detection scope / known limitation: this is a STRING gate over the literal
# Bash command. It detects `git` as a command word even behind a path prefix
# (e.g. `/usr/bin/git`, `./git`, `cd x && /usr/bin/git push`). It does NOT, and
# cannot, see git invoked through interpreter / script / eval indirection —
# `python -c "...subprocess git..."`, `bash some-script.sh` (git inside the
# script), `eval "$cmd"`, or variable indirection (`G=git; $G push`). Those are
# inherent limitations of any string-level gate and are intentionally out of
# scope here.
#
# Input:  PreToolUse JSON via stdin, e.g.
#   {"tool_name":"Bash","agent_id":"a8e...","agent_type":"general-purpose",
#    "tool_input":{"command":"git clean -fd"}}
# Output: hookSpecificOutput decision (deny / allow).
set -euo pipefail

INPUT=$(cat)

# THE PARSER CHAIN MUST HAVE A THIRD RUNG, AND THIS ONE DID NOT.
# jq -> python3 -> grep. Without the grep rung, a machine carrying NEITHER jq nor
# python3 — an ordinary slim CI or dev container — made every json_get return
# empty. An empty .agent_id then read as "not a subagent", and this hook returned
# ALLOW for a subagent `git push` that it denies on any normal machine. Verified
# against a PATH holding neither: deny -> allow. Principle VI, the CRITICAL one,
# silently stopped holding, and nothing told the adopter. `git-safety-gate.sh`
# already carried this third rung, which is exactly why it survived the same
# test; the two hooks are now consistent.
have_structured_parser() {
  command -v jq >/dev/null 2>&1 || command -v python3 >/dev/null 2>&1
}

json_get() { # key
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$INPUT" | jq -r "$1 // empty" 2>/dev/null && return
  fi
  if command -v python3 >/dev/null 2>&1; then
    printf '%s' "$INPUT" | python3 -c \
      "import sys,json
d=json.load(sys.stdin)
keys='${1//[.\"]/ }'.split()
v=d
for k in keys:
    v=v.get(k) if isinstance(v,dict) else None
print(v if v is not None else '')" 2>/dev/null && return
  fi
  # Last rung: read the raw payload as text. A string gate on JSON, so it cannot
  # see through escaping or nesting — which is why the degraded-parse branch
  # below refuses to treat "I found nothing" as "there is nothing".
  leaf=${1##*.}
  printf '%s' "$INPUT" \
    | grep -oE "\"$leaf\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" \
    | head -1 | sed "s/.*\"$leaf\"[^\"]*\"//; s/\"$//"
}

AGENT_ID="$(json_get '.agent_id' || true)"
COMMAND="$(json_get '.tool_input.command' || true)"
[ -z "$COMMAND" ] && COMMAND="$(json_get '.command' || true)"

# FAIL CLOSED ON A DEGRADED PARSE, never open. With no structured parser we are
# reading JSON with grep, so "no agent_id found" is not evidence that this is the
# main agent — it is evidence that we cannot tell. If the payload mentions
# agent_id at all while we are in that state, treat the caller as a subagent and
# let the allowlist decide. The cost of being wrong this way is a main-agent
# read-only git call taking the allowlisted path; the cost of the other way is
# the hole this comment exists because of.
if [ -z "$AGENT_ID" ] && ! have_structured_parser; then
  # Keyed on `agent_id` ONLY. `agent_type` was in this list and came out on
  # external review: it can be present for a TOP-LEVEL session, so matching it
  # would classify a main agent as a subagent and deny its legitimate git —
  # trading a silent hole for a silent blockage. `agent_id` is the documented
  # discriminator this hook uses everywhere else, so it is the only honest
  # degraded-mode signal.
  case "$INPUT" in
    *'"agent_id"'*) AGENT_ID="unknown-degraded-parse" ;;
  esac
fi

allow() {
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"allow"}}\n'
  exit 0
}
deny() {
  local reason="$1" esc
  esc=$(printf '%s' "$reason" | sed 's/\\/\\\\/g; s/"/\\"/g')
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$esc"
  exit 0
}

# LOOM-0044. An empty COMMAND used to pass every check below simply because it
# "does not look like git" — which is only sound when we can actually READ the
# command. With no structured parser the payload is being scanned with grep, so
# an empty extraction means we cannot tell what a subagent is about to run, and
# the one thing this hook exists to prevent (a subagent's mutating git) is
# exactly what an unreadable command could be. Deny the subagent; the main agent
# is untouched, since its git is gated by git-safety-gate.sh regardless.
#
# Closes the EMPTY case only. A wrongly-extracted NON-EMPTY value from the grep
# rung is still trusted here — see the note in protect-governance-files.sh and
# the threat model; that residual needs the grep rung out of security decisions
# entirely, not a wider patch.
if [ -z "$COMMAND" ] && [ -n "$AGENT_ID" ] && ! have_structured_parser; then
  deny "Cannot read the command for this subagent call: neither jq nor python3 is on PATH, so this hook is parsing its payload with grep and got no value. A subagent is denied rather than allowed on an unreadable payload, because mutating git is precisely what it may not run. Install jq or python3 (a session-time requirement in the adopt README) and retry."
fi

# The /update-loom engine runs its own git inside `sh update-loom.sh`, where this
# string gate cannot see it (design §2.1). So for a subagent this is an ALLOWLIST,
# not a list of banned modes: a Bash command that names the engine is DENIED
# unless it (a) carries one of --status, --detect-base, --plan or --help, (b)
# carries none of the engine's other modes and no --selftest-* (quoted or not),
# and (c) carries neither --upstream-url nor --i-am-pointing-at-a-fork.
#
# Those four modes are "no-commit", NOT "read-only": --detect-base and --plan
# fetch upstream into a local ref, and they may heal a crashed stage's leftovers.
# They never commit and never touch the working tree's tracked files, which is the
# line this guard holds. A subagent that only wants to READ the engine uses the
# Read/Grep tools: any Bash command naming the engine with no allowed mode is
# denied, so `grep x update-loom.sh` is refused on purpose.
#
# The engine is recognised by the token `update-loom.` followed by anything that
# is neither a space nor a slash — so update-loom.sh, update-loom.s?, update-loom.*
# and the bootstrap copy all name it, while update-loom-common.sh, the
# tests/update-loom/ directory and test_update_loom.sh do not. The (b) list is
# matched with NO boundary on the left so "--stage", '--finish' and \--undo are all
# seen. Checked before the verdict lib so it holds on the fail-safe path too.
# Residuals (a string gate, as with git above): a copied or renamed engine, eval,
# a path held in a variable, or a mode name assembled from quoted pieces are not
# seen. Documented in .docs/architecture/governance-threat-model.md.
if [ -n "$AGENT_ID" ] \
   && printf '%s' "$COMMAND" | grep -qE 'update-loom\.[^[:space:]/]*'; then
  ul_reason=""
  if ! printf '%s' "$COMMAND" | grep -qE '(^|[^A-Za-z0-9_-])--(status|detect-base|plan|help)([^A-Za-z0-9_-]|$)'; then
    ul_reason="it carries none of --status, --detect-base, --plan or --help"
  elif printf '%s' "$COMMAND" | grep -qE -- '--(set-base|bootstrap-copy|adapt-save|mark-unresolved|stage|abandon|finish|undo|selftest-)'; then
    ul_reason="it carries a mode that builds, lands, reverts or probes the update"
  elif printf '%s' "$COMMAND" | grep -qE -- '--(upstream-url|i-am-pointing-at-a-fork)'; then
    ul_reason="it repoints the updater"
  fi
  if [ -n "$ul_reason" ]; then
    AGENT_TYPE="$(json_get '.agent_type' || true)"
    deny "The /update-loom engine is restricted for subagents to --status, --detect-base, --plan and --help (no-commit modes); ${ul_reason}. Subagent '${AGENT_TYPE:-unknown}': to read the engine use the Read/Grep tools, and return to the main agent, which runs the update with the user. Blocked: '${COMMAND}'"
  fi
fi

# Decision via the shared verdict lib (the L2 "verdict function" seam — see
# .docs/architecture/governance-threat-model.md). This hook is the Claude Code
# reference ADAPTER: it parses the payload, calls the verdict function, and maps
# the verdict to a PreToolUse decision. Off-host adapters call the SAME function.
# The git word-boundary detection (path prefixes /usr/bin/git, ./git; substrings
# like "digit"/"github" excluded) lives in loom_git_is_invoke. Fail OPEN on an
# infra gap (missing lib), matching guard-dangerous-commands' posture.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERDICT_LIB="$(cd "$SCRIPT_DIR/../../../.." && pwd)/.logic-loom/lib/governance-verdicts.sh"
# shellcheck disable=SC1090
{ [ -f "$VERDICT_LIB" ] && source "$VERDICT_LIB"; } 2>/dev/null || true

if declare -f loom_verdict_subagent_git >/dev/null 2>&1; then
  if [ "$(loom_verdict_subagent_git "$COMMAND" "$AGENT_ID")" = "deny" ]; then
    AGENT_TYPE="$(json_get '.agent_type' || true)"
    deny "Mutating git is restricted to the main agent (direct user request only). Subagent '${AGENT_TYPE:-unknown}' may run ONLY allowlisted read-only git (status, log, diff, show, branch/tag/stash listing, rev-parse, config --get, worktree list, ...) with no code-executing global flags (-c, --git-dir, --work-tree, --exec-path) and no command substitution. Return findings to the main agent, which will run git with user approval. Blocked: '${COMMAND}'"
  fi
  # Same rule for the GitHub CLI. `gh pr create` / `gh pr merge` /
  # `gh workflow run` mutate the repository server-side, so a subagent that may
  # not run `git push` must not be able to merge a PR either. Categorical (reads
  # included), matching the git rule.
  if declare -f loom_verdict_subagent_gh >/dev/null 2>&1 \
     && [ "$(loom_verdict_subagent_gh "$COMMAND" "$AGENT_ID")" = "deny" ]; then
    AGENT_TYPE="$(json_get '.agent_type' || true)"
    deny "The GitHub CLI is restricted to the main agent (direct user request only). Subagent '${AGENT_TYPE:-unknown}' may not run gh — a subagent must not create/merge PRs or dispatch workflows. Return findings to the main agent. Blocked: '${COMMAND}'"
  fi
  allow
fi

# Fail-SAFE fallback (verdict lib unavailable): this is the LAST line against a
# subagent's destructive git (git clean/reset/checkout). The lib is normally
# present and self-protected; if it is somehow gone we DENY any subagent git
# inline rather than failing open — the deny that this hook exists to enforce
# must not evaporate because a dependency went missing.
#
# This fallback is DELIBERATELY CATEGORICAL: it denies ALL subagent git, reads
# included. Do NOT teach it the §7.3 read-only allowlist. A second, simpler
# implementation of the allowlist here would be a second thing to get wrong, and
# the only cost of being categorical is that a worker loses `git status` during
# the window where the governance lib is missing — which is a window that should
# be loud anyway.
if [ -n "$AGENT_ID" ] && printf '%s' "$COMMAND" | grep -qE '(^|[^[:alnum:]_])([^[:space:]]*/)?git([[:space:]]|$)'; then
  AGENT_TYPE="$(json_get '.agent_type' || true)"
  deny "Git is restricted to the main agent (verdict lib unavailable — failing safe). Subagent '${AGENT_TYPE:-unknown}' may not run git. Blocked: '${COMMAND}'"
fi
if [ -n "$AGENT_ID" ] && printf '%s' "$COMMAND" | grep -qE '(^|[^[:alnum:]_])([^[:space:]]*/)?gh([[:space:]]|$)'; then
  AGENT_TYPE="$(json_get '.agent_type' || true)"
  deny "The GitHub CLI is restricted to the main agent (verdict lib unavailable — failing safe). Subagent '${AGENT_TYPE:-unknown}' may not run gh. Blocked: '${COMMAND}'"
fi
allow
