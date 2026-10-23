#!/bin/sh
# Check for note backlog-dashboard: .claude/settings.json has a SessionStart hook that
# runs .logic-loom/scripts/bash/regenerate-backlog-dashboard.sh; the script exists,
# parses (bash -n, never executed) and runs no git or network command; the two
# generators it calls exist; the SessionStart hooks LogicLoom shipped before are
# reported if missing (rule R1 keeps every other hook, LogicLoom's or the adopter's,
# during the update itself). The repo key in .logic-loom/config/project.conf is the
# customer's own setting and is not judged here.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Reads JSON only
# through json-flat.sh. Exit 0 = holds; non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
tools=${UPDATE_TOOLS:-$root/plugins/loom-maintenance/scripts}
settings="$root/.claude/settings.json"
regen_rel='.logic-loom/scripts/bash/regenerate-backlog-dashboard.sh'
index_rel='.logic-loom/scripts/bash/build-backlog-index.sh'
dash_rel='.logic-loom/scripts/bash/build-backlog-dashboard.sh'
bad=

# --- 1. the hook triple, and the SessionStart triples shipped before it
if [ -f "$settings" ] && flat=$(sh "$tools/json-flat.sh" "$settings" 2>/dev/null); then
  # on_session_start TEXT : some SessionStart hook command contains TEXT
  on_session_start() {
    printf '%s\n' "$flat" | awk -F '\t' -v g="$1" '
      $1 ~ "^/hooks/SessionStart/[0-9]+/hooks/[0-9]+/command$" && index($2, g) > 0 { f = 1 }
      END { exit (f ? 0 : 1) }'
  }
  on_session_start "$regen_rel" || bad="$bad .claude/settings.json(no-SessionStart-hook-for-regenerate-backlog-dashboard.sh)"
  # The two SessionStart hooks shipped before this note. Rule R1 already refuses an
  # update that drops one; if this copy lacks one, that was the copy's own earlier
  # choice, which a safety check must not override, so it is reported, not failed.
  for prior in '.claude/hooks/worktree-port-namespace.sh' '.logic-loom/scripts/bash/check-dev-branch-base.sh --event SessionStart'; do
    on_session_start "$prior" || printf 'WARN .claude/settings.json has no SessionStart hook running %s; LogicLoom ships one.\n' "$prior"
  done
else
  bad="$bad .claude/settings.json(missing-or-unreadable)"
fi

# --- 2. the hook script: present, parses, no git, no network
regen="$root/$regen_rel"
if [ -f "$regen" ]; then
  if command -v bash >/dev/null 2>&1; then
    bash -n "$regen" >/dev/null 2>&1 || bad="$bad $regen_rel(does-not-parse)"
  fi
  if awk '
    /^[ \t]*#/ { next }
    /(^|[;&|(`$ \t])(git|curl|wget|nc|ssh)([ \t]|$)/ { f = 1 }
    END { exit (f ? 0 : 1) }' "$regen"; then
    bad="$bad $regen_rel(runs-git-or-network)"
  fi
else
  bad="$bad $regen_rel(missing)"
fi

# --- 3. the generators it calls
[ -f "$root/$index_rel" ] || bad="$bad $index_rel(missing)"
[ -f "$root/$dash_rel" ] || bad="$bad $dash_rel(missing)"

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=The backlog dashboard does not refresh itself at session start, or a hook LogicLoom shipped before is no longer wired:%s; take this update and one SessionStart hook is added beside the ones you have.\n' "$bad"
exit 1
