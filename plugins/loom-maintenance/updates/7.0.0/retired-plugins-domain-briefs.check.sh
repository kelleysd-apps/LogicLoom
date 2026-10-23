#!/bin/sh
# Check for note retired-plugins-domain-briefs: nothing in this project is wired to the seven retired domain plugins.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Reads JSON only
# through json-flat.sh. Exit 0 = holds (or skip=); non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
tools=${UPDATE_TOOLS:-$root/plugins/loom-maintenance/scripts}
settings="$root/.claude/settings.json"
mcp="$root/.mcp.json"
# name:successor pairs ("-" = no successor)
pairs="sdd-domain-backend:plugins/loom-governance/domain-briefs/backend.md sdd-domain-database:plugins/loom-governance/domain-briefs/database.md sdd-domain-devops:plugins/loom-governance/domain-briefs/devops.md sdd-domain-frontend:plugins/loom-governance/domain-briefs/frontend.md sdd-domain-performance:plugins/loom-governance/domain-briefs/performance.md sdd-domain-security:plugins/loom-governance/domain-briefs/security.md sdd-domain-testing:plugins/loom-governance/domain-briefs/testing.md"
# bare tokens to look for in hook commands, command stubs and .mcp.json
tokens=""

names=""
for p in $pairs; do names="$names ${p%%:*}"; done

# hit TEXT-ON-STDIN: exit 0 when any retired plugin path or component token appears
# as a whole path (the next character is not part of a name).
hit() {
  awk -v names="$names" -v toks="$tokens" '
    BEGIN { nn = split(names, N, " "); nt = split(toks, T, " ") }
    {
      for (i = 1; i <= nn; i++) if (N[i] != "") {
        s = $0
        while ((k = index(s, "plugins/" N[i])) > 0) {
          rest = substr(s, k + 8 + length(N[i]), 1)
          if (rest == "" || rest !~ /[A-Za-z0-9_-]/) found = 1
          s = substr(s, k + 8 + length(N[i]))
        }
      }
      for (i = 1; i <= nt; i++) if (T[i] != "" && index($0, T[i]) > 0) found = 1
    }
    END { exit (found ? 0 : 1) }
  '
}

wired=""

if [ -f "$settings" ]; then
  if sh "$tools/json-flat.sh" "$settings" 2>/dev/null \
    | awk -F '\t' '$1 ~ "^/hooks/.*/command$" { print $2 }' | hit; then
    wired="$wired .claude/settings.json"
  fi
fi

if [ -d "$root/.claude/commands" ]; then
  for f in "$root"/.claude/commands/*.md; do
    [ -f "$f" ] || continue
    if hit < "$f"; then wired="$wired .claude/commands/${f##*/}"; fi
  done
fi

if [ -f "$mcp" ]; then
  if sh "$tools/json-flat.sh" "$mcp" 2>/dev/null | tr '\t' '\n' | hit; then
    wired="$wired .mcp.json"
  fi
fi

list="$root/.logic-loom/config/retired-plugins.txt"
if [ ! -f "$list" ]; then
  printf 'hint=The list of retired plugins is missing; take this update and it is added.\n'
  exit 1
fi
for n in $names; do
  if ! awk -v n="$n" '$0 == n { f = 1 } END { exit (f ? 0 : 1) }' "$list"; then
    printf 'hint=%s is not on your list of retired plugins; take this update and it is.\n' "$n"
    exit 1
  fi
done
for p in $pairs; do
  b=${p#*:}
  if [ ! -f "$root/$b" ]; then
    printf 'hint=The domain brief %s is missing; take this update and it is added.\n' "$b"
    exit 1
  fi
done
if [ -n "$wired" ]; then
  printf 'WARN still pointing at a retired item:%s\n' "$wired"
  printf 'hint=Something in your settings or commands still points at a retired plugin; take this update and the pointer is removed, your directory stays.\n'
  exit 1
fi

for p in $pairs; do
  n=${p%%:*}; s=${p#*:}
  if [ -d "$root/plugins/$n" ]; then
    printf 'WARN plugins/%s is on disk; nothing is wired to it; replaced by: %s. To remove it yourself: git rm -r plugins/%s\n' "$n" "$s" "$n"
  fi
done
exit 0
