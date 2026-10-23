#!/bin/sh
# Check for note retired-components: nothing in this project is wired to the retired sdd-marketplace server and leftover scaffolding.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Reads JSON only
# through json-flat.sh. Exit 0 = holds (or skip=); non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
tools=${UPDATE_TOOLS:-$root/plugins/loom-maintenance/scripts}
settings="$root/.claude/settings.json"
mcp="$root/.mcp.json"
# name:successor pairs ("-" = no successor)
pairs=""
# bare tokens to look for in hook commands, command stubs and .mcp.json
tokens="sdd-marketplace src/sdd/__init__.py .specify/config/refinement.conf plugins/migrate-to-plugins.sh plugins/create-domain-plugin.sh"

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

if [ -n "$wired" ]; then
  printf 'WARN still pointing at a retired item:%s\n' "$wired"
  printf 'hint=Something in your settings, commands or .mcp.json still points at a retired component; take this update and the pointer is removed, your files stay.\n'
  exit 1
fi

for t in $tokens; do
  case $t in
    sdd-marketplace) continue;;
  esac
  if [ -e "$root/$t" ]; then
    printf 'WARN %s is on disk; nothing is wired to it. To remove it yourself: git rm %s\n' "$t" "$t"
  fi
done
exit 0
