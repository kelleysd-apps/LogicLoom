#!/bin/sh
# build-update-bundle.sh -- generates plugins/loom-maintenance/updates/BUNDLE.sha256,
# the manifest of the updater bundle: exactly the files a 6.x copy must accept first
# so that /update-loom works (design 3.2). POSIX sh. Runs no git, writes only the
# manifest, and reads only files listed here or under the notes folder.
#
# Usage: sh .logic-loom/scripts/bash/build-update-bundle.sh [--write|--check|--print] [--root DIR]
#   --print   (default) the manifest on stdout
#   --write   regenerate <root>/plugins/loom-maintenance/updates/BUNDLE.sha256
#   --check   exit 1 when the committed manifest differs from a fresh one
#   exit 2    a member is missing, no sha256 tool exists, or a bad flag
#
# One row per file, sorted by path (C locale): `<sha256 hex>  <path>`, the form
# `update-loom.sh --status` reads (hash tool order sha256sum, shasum -a 256, openssl).
# The set: the engine family, the skill, the command and its bridge stub, the two
# read-only agents, the retired-plugin list, the channel map, and every file under
# plugins/loom-maintenance/updates/ except the manifest itself. Adding a note or
# editing a member makes the manifest stale; --check (and tests/contract/
# test_update_bundle.sh) fails until --write is run again.
set -u

BUNDLE_REL=plugins/loom-maintenance/updates/BUNDLE.sha256
NOTES_REL=plugins/loom-maintenance/updates

FIXED_MEMBERS='plugins/loom-maintenance/scripts/update-loom.sh
plugins/loom-maintenance/scripts/update-loom-common.sh
plugins/loom-maintenance/scripts/json-valid.sh
plugins/loom-maintenance/scripts/json-flat.sh
plugins/loom-maintenance/scripts/security-invariants.sh
plugins/loom-maintenance/scripts/updates-lint.sh
plugins/loom-maintenance/scripts/updates-checks.sh
plugins/loom-maintenance/skills/update-loom/SKILL.md
plugins/loom-maintenance/commands/update-loom.md
.claude/commands/update-loom.md
.claude/agents/update-adapter.md
.claude/agents/update-reviewer.md
.logic-loom/config/retired-plugins.txt
.logic-loom/config/update-channels.conf'

mode=print
root=
while [ $# -gt 0 ]; do
  case $1 in
    --write) mode=write;;
    --check) mode=check;;
    --print) mode=print;;
    --root)
      shift
      [ $# -gt 0 ] || { echo 'error --root needs a directory' >&2; exit 2; }
      root=$1;;
    *) echo "error unknown argument: $1" >&2; exit 2;;
  esac
  shift
done
if [ -z "$root" ]; then
  root=$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd) || exit 2
fi
[ -d "$root" ] || { echo "error not a directory: $root" >&2; exit 2; }

sha256_of() { # FILE -> hex on stdout; returns 1 when no tool works
  if command -v sha256sum >/dev/null 2>&1; then
    if h=$(sha256sum "$1" 2>/dev/null) && [ -n "$h" ]; then printf '%s\n' "${h%% *}"; return 0; fi
  fi
  if command -v shasum >/dev/null 2>&1; then
    if h=$(shasum -a 256 "$1" 2>/dev/null) && [ -n "$h" ]; then printf '%s\n' "${h%% *}"; return 0; fi
  fi
  if command -v openssl >/dev/null 2>&1; then
    if h=$(openssl dgst -sha256 "$1" 2>/dev/null) && [ -n "$h" ]; then printf '%s\n' "${h##* }"; return 0; fi
  fi
  return 1
}

tmp=$(mktemp -d "${TMPDIR:-/tmp}/bundle-gen.XXXXXX") || exit 2
trap 'rm -rf "$tmp"' EXIT

# the member list: fixed set plus the notes folder, minus the manifest itself
{
  printf '%s\n' "$FIXED_MEMBERS"
  if [ -d "$root/$NOTES_REL" ]; then
    ( cd "$root" && find "$NOTES_REL" -type f -print ) | grep -v -x "$BUNDLE_REL"
  fi
} | LC_ALL=C sort -u > "$tmp/members"

missing=
: > "$tmp/rows"
while IFS= read -r m; do
  [ -n "$m" ] || continue
  if [ ! -f "$root/$m" ]; then missing="$missing $m"; continue; fi
  if ! hx=$(sha256_of "$root/$m"); then
    echo 'error no sha256 tool (sha256sum, shasum, openssl) is available' >&2
    exit 2
  fi
  printf '%s  %s\n' "$hx" "$m" >> "$tmp/rows"
done < "$tmp/members"

if [ -n "$missing" ]; then
  echo "error bundle members are missing:" >&2
  for m in $missing; do echo "  $m" >&2; done
  exit 2
fi

case $mode in
  print) cat "$tmp/rows";;
  write)
    mkdir -p "$root/$NOTES_REL" || exit 2
    cp "$tmp/rows" "$root/$BUNDLE_REL" || exit 2
    printf 'wrote %s (%s rows)\n' "$BUNDLE_REL" "$(wc -l < "$tmp/rows" | tr -d ' ')";;
  check)
    if [ -f "$root/$BUNDLE_REL" ] && cmp -s "$tmp/rows" "$root/$BUNDLE_REL"; then
      printf 'ok %s is current (%s rows)\n' "$BUNDLE_REL" "$(wc -l < "$tmp/rows" | tr -d ' ')"
    else
      printf 'stale %s does not match the tree; run: sh .logic-loom/scripts/bash/build-update-bundle.sh --write\n' "$BUNDLE_REL"
      exit 1
    fi;;
esac
exit 0
