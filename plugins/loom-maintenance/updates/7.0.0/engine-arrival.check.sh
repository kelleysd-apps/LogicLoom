#!/bin/sh
# Check for note engine-arrival: the updater bundle is complete and unmodified, the
# command is bridged and registered, and the two helper agents are read-only.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Exit 0 = holds;
# non-zero with a last line hint= = fails. skip= with exit 0 = cannot be verified here.
set -u

root=${REPO_ROOT:-.}
tools=${UPDATE_TOOLS:-$root/plugins/loom-maintenance/scripts}
bundle="$root/plugins/loom-maintenance/updates/BUNDLE.sha256"
bad=

# sha256 of a file, by the same tool order the engine uses; empty when none works
hash_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    h=$(sha256sum "$1" 2>/dev/null) && [ -n "$h" ] && { printf '%s' "${h%% *}"; return 0; }
  fi
  if command -v shasum >/dev/null 2>&1; then
    h=$(shasum -a 256 "$1" 2>/dev/null) && [ -n "$h" ] && { printf '%s' "${h%% *}"; return 0; }
  fi
  if command -v openssl >/dev/null 2>&1; then
    h=$(openssl dgst -sha256 "$1" 2>/dev/null) && [ -n "$h" ] && { printf '%s' "${h##* }"; return 0; }
  fi
  return 1
}

# --- the bundle manifest: present, every row true, and it covers the whole updater
if [ ! -f "$bundle" ]; then
  bad="$bad BUNDLE.sha256(missing)"
else
  if ! command -v sha256sum >/dev/null 2>&1 && ! command -v shasum >/dev/null 2>&1 \
     && ! command -v openssl >/dev/null 2>&1; then
    printf 'skip=no sha256 tool on this machine, so the bundle cannot be verified\n'
    exit 0
  fi
  rows=0
  while IFS= read -r line || [ -n "$line" ]; do
    case $line in ''|'#'*) continue;; esac
    want=${line%% *}
    path=${line#"$want"}
    while :; do case $path in ' '*) path=${path# };; *) break;; esac; done
    case $path in '*'*) path=${path#?};; esac
    [ -n "$path" ] || continue
    rows=$((rows + 1))
    if [ ! -f "$root/$path" ]; then bad="$bad $path(missing)"; continue; fi
    got=$(hash_of "$root/$path") || got=
    [ "$got" = "$want" ] || bad="$bad $path(changed)"
  done < "$bundle"
  [ "$rows" -gt 0 ] || bad="$bad BUNDLE.sha256(empty)"
  for need in \
    plugins/loom-maintenance/scripts/update-loom.sh \
    plugins/loom-maintenance/scripts/update-loom-common.sh \
    plugins/loom-maintenance/scripts/json-valid.sh \
    plugins/loom-maintenance/scripts/json-flat.sh \
    plugins/loom-maintenance/scripts/security-invariants.sh \
    plugins/loom-maintenance/scripts/updates-lint.sh \
    plugins/loom-maintenance/scripts/updates-checks.sh \
    plugins/loom-maintenance/skills/update-loom/SKILL.md \
    plugins/loom-maintenance/commands/update-loom.md \
    .claude/commands/update-loom.md \
    .claude/agents/update-adapter.md \
    .claude/agents/update-reviewer.md \
    .logic-loom/config/retired-plugins.txt \
    .logic-loom/config/update-channels.conf
  do
    grep -q "  $need\$" "$bundle" || bad="$bad $need(not-in-bundle)"
  done
fi

# --- the command is bridged and registered (JSON read by content, never by layout)
flat() { sh "$tools/json-flat.sh" "$1" 2>/dev/null; }
tab=$(printf '\t')
bm="$root/.claude/commands/.bridge-manifest.json"
if [ -f "$bm" ]; then
  src=$(flat "$bm" | awk -F "$tab" '$1 == "/bridged/update-loom/source" { print $2; exit }')
  [ "$src" = plugins/loom-maintenance/commands/update-loom.md ] || bad="$bad .bridge-manifest.json(update-loom-not-bridged)"
else
  bad="$bad .bridge-manifest.json(missing)"
fi
pj="$root/plugins/loom-maintenance/.claude-plugin/plugin.json"
if [ -f "$pj" ]; then
  fl=$(flat "$pj")
  printf '%s\n' "$fl" | awk -F "$tab" '$1 ~ /^\/commands\/list\// && $2 == "update-loom" { f = 1 } END { exit f ? 0 : 1 }' \
    || bad="$bad plugin.json(commands)"
  printf '%s\n' "$fl" | awk -F "$tab" '$1 ~ /^\/skills\/list\// && $2 == "update-loom" { f = 1 } END { exit f ? 0 : 1 }' \
    || bad="$bad plugin.json(skills)"
else
  bad="$bad plugin.json(missing)"
fi

# --- the helper agents may read and search, nothing else
agent_tools() { # FILE : the tool names in the frontmatter, one per line, sorted
  awk '
    NR == 1 { if ($0 != "---") exit; next }
    $0 == "---" { exit }
    /^tools:/ {
      v = $0; sub(/^tools:[ \t]*/, "", v)
      if (v != "") { n = split(v, a, /[ \t]*,[ \t]*/); for (i = 1; i <= n; i++) print a[i]; t = 0 } else t = 1
      next
    }
    t && /^[ \t]+-[ \t]/ { v = $0; sub(/^[ \t]+-[ \t]*/, "", v); sub(/[ \t]+$/, "", v); print v; next }
    t { t = 0 }
  ' "$1" | sort
}
for a in update-adapter update-reviewer; do
  f="$root/.claude/agents/$a.md"
  if [ ! -f "$f" ]; then bad="$bad .claude/agents/$a.md(missing)"; continue; fi
  got=$(agent_tools "$f" | tr '\n' ' ')
  [ "$got" = "Glob Grep Read " ] || bad="$bad .claude/agents/$a.md(tools:${got% })"
done

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=The updater is incomplete, altered or not read-only here:%s; take this update and it is restored.\n' "$bad"
exit 1
