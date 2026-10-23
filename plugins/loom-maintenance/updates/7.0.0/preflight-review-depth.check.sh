#!/bin/sh
# Check for note preflight-review-depth: .claude/settings.json runs
# .claude/hooks/user-prompt-submit/governance-preflight.sh on UserPromptSubmit; the
# script exists and parses (bash -n, never executed), carries the REVIEW DEPTH step,
# has the gtimeout fallback, and never calls timeout unconditionally (a line that runs
# `timeout ...` directly is the macOS empty-memory bug); and
# .claude/hooks/user-prompt-submit/README.md no longer cites the old skill path.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Reads JSON only
# through json-flat.sh. Exit 0 = holds; non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
tools=${UPDATE_TOOLS:-$root/plugins/loom-maintenance/scripts}
settings="$root/.claude/settings.json"
hook_rel='.claude/hooks/user-prompt-submit/governance-preflight.sh'
readme_rel='.claude/hooks/user-prompt-submit/README.md'
old_skill='.claude/skills/governance/governance-preflight/SKILL.md'
bad=

# --- 1. wired on UserPromptSubmit
if [ -f "$settings" ] && flat=$(sh "$tools/json-flat.sh" "$settings" 2>/dev/null); then
  if ! printf '%s\n' "$flat" | awk -F '\t' -v g="$hook_rel" '
    $1 ~ "^/hooks/UserPromptSubmit/[0-9]+/hooks/[0-9]+/command$" && index($2, g) > 0 { f = 1 }
    END { exit (f ? 0 : 1) }'; then
    bad="$bad .claude/settings.json(preflight-not-wired-on-UserPromptSubmit)"
  fi
else
  bad="$bad .claude/settings.json(missing-or-unreadable)"
fi

# --- 2. the hook body
hook="$root/$hook_rel"
if [ -f "$hook" ]; then
  if command -v bash >/dev/null 2>&1; then
    bash -n "$hook" >/dev/null 2>&1 || bad="$bad $hook_rel(does-not-parse)"
  fi
  grep -F -q 'REVIEW DEPTH' "$hook" || bad="$bad $hook_rel(no-REVIEW-DEPTH-step)"
  res=$(awk '
    /^[ \t]*#/ { next }
    index($0, "gtimeout") > 0 { g = 1 }
    # a direct call: timeout at a command position, e.g. =$(timeout 2 ...) or a bare
    # `timeout 2 ...` line; `command -v timeout` and a quoted "timeout" value are not calls
    /(^|[;&|(`][ \t]*|\$\([ \t]*)timeout[ \t]+[^-]/ && $0 !~ /command[ \t]+-v[ \t]+timeout/ { d = 1 }
    END {
      if (!g) print "no-gtimeout-fallback"
      if (d) print "calls-timeout-unconditionally"
    }' "$hook")
  for r in $res; do bad="$bad $hook_rel($r)"; done
else
  bad="$bad $hook_rel(missing)"
fi

# --- 3. the README points at the skill where it lives
if [ -f "$root/$readme_rel" ] && grep -F -q "$old_skill" "$root/$readme_rel"; then
  bad="$bad $readme_rel(cites-old-skill-path)"
fi

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=The preflight hook has no review-depth step, can return empty memory on a stock Mac, or is not wired:%s; take this update and it names a review depth and finds your memory without GNU timeout.\n' "$bad"
exit 1
