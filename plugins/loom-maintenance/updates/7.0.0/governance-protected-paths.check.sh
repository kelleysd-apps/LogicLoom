#!/bin/sh
# Check for note governance-protected-paths: .logic-loom/config/governance.conf has a
# valid protected_paths entry covering each of the six updater paths, and the two
# entries shipped before (memory-backend.conf, brain.conf) are still covered.
# An entry covers a path when it equals it or is a parent directory of it; a trailing
# /* is spelling (dir == dir/*). Entries the guard ignores (other glob characters, an
# absolute path, ~, a .. segment) cover nothing, exactly as the guard reads them.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Exit 0 = holds;
# non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
conf="$root/.logic-loom/config/governance.conf"
need='plugins/loom-maintenance/scripts
plugins/loom-maintenance/updates
.claude/agents/update-adapter.md
.claude/agents/update-reviewer.md
.logic-loom/config/framework-upstream.conf
.claude/policies/tool-restrictions.json
.logic-loom/config/memory-backend.conf
.logic-loom/config/brain.conf'

if [ ! -f "$conf" ]; then
  printf 'hint=.logic-loom/config/governance.conf is missing, so none of the updater files is protected; take this update and it is restored with the six protected_paths entries.\n'
  exit 1
fi

missing=$(printf '%s\n' "$need" | awk '
  NR == FNR { if ($0 != "") { nn++; want[nn] = $0 }; next }
  { sub(/\r$/, "") }
  /^[ \t]*#/ { next }
  {
    line = $0; sub(/#.*/, "", line)
    i = index(line, "="); if (i == 0) next
    key = substr(line, 1, i - 1); val = substr(line, i + 1)
    gsub(/^[ \t]+|[ \t]+$/, "", key); gsub(/^[ \t]+|[ \t]+$/, "", val)
    if (key != "protected_paths" || val == "") next
    if (substr(val, length(val) - 1) == "/*") val = substr(val, 1, length(val) - 2)
    while (substr(val, 1, 2) == "./") val = substr(val, 3)
    while (length(val) > 1 && substr(val, length(val)) == "/") val = substr(val, 1, length(val) - 1)
    if (val == "" || val ~ /[*?\[\]\\]/ || substr(val, 1, 1) == "/" || substr(val, 1, 1) == "~") next
    if (val ~ /(^|\/)\.\.(\/|$)/) next
    ne++; ent[ne] = val
  }
  END {
    for (j = 1; j <= nn; j++) {
      w = want[j]; ok = 0
      for (k = 1; k <= ne; k++) {
        e = ent[k]
        if (w == e || substr(w, 1, length(e) + 1) == e "/") { ok = 1; break }
      }
      if (!ok) printf " %s", w
    }
  }' - "$conf")

if [ -z "$missing" ]; then exit 0; fi
printf 'hint=.logic-loom/config/governance.conf does not protect:%s; take this update and a subagent can no longer rewrite the updater or its trust root, and a main-agent edit asks you first.\n' "$missing"
exit 1
