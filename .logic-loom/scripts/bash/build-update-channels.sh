#!/bin/sh
# build-update-channels.sh -- generates .logic-loom/config/update-channels.conf, the
# channel map the /update-loom engine reads (design 1.4), from the adopt installer's
# payload manifest, packaging/adopt/payload-manifest.txt. MAINTAINER-ONLY: stripped
# from the shipped tree (template-strip-manifest.txt). POSIX sh + awk. Runs no git and
# writes only the map.
#
# Usage: sh .logic-loom/scripts/bash/build-update-channels.sh [--print|--write|--check] [--root DIR]
#   --print   (default) the map on stdout
#   --write   regenerate <root>/.logic-loom/config/update-channels.conf
#   --check   exit 1 when the committed map differs from a fresh one
#   exit 2    no manifest, a `defer:` row still standing, or a bad flag
#
# The manifest is the source; the map is a view of it. The mapping, row for row:
#   include: <path> [:: <group>]   -> harness = <path> :: <group>
#                                     group is `hooks` for .claude/hooks and `harness` for
#                                     everything else unless the row names one
#   #@group <name> :: <bundle>   -> nothing. The directive is parsed and VALIDATED (an
#                                     unknown or malformed directive, a missing bundle
#                                     file, or an empty one exits 2) so the installer's
#                                     group stays checked, but it adds no rows: the
#                                     `updater` group is an installer-side subset, and the
#                                     engine sees those paths as `harness` (their include
#                                     rows' group).
#   exclude: <pattern>             -> adopt-exclude = <pattern>
#   rename:  <src> :: <dst>        -> rename = <src> :: <dst>
#   merge:   <path> :: <strategy>  -> merge = <path>
#   author: / defer: / comments    -> nothing (an author row is installed by the package,
#                                     not a channel; a standing defer: is an undecided
#                                     manifest and is refused)
# Rows keep the manifest's order. The `manifest-version` header is the map's own
# format version, not the manifest's.
set -u

MAN_REL=packaging/adopt/payload-manifest.txt
MAP_REL=.logic-loom/config/update-channels.conf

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
[ -f "$root/$MAN_REL" ] || { echo "error no payload manifest: $MAN_REL" >&2; exit 2; }

tmp=$(mktemp -d "${TMPDIR:-/tmp}/channels-gen.XXXXXX") || exit 2
trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/head" <<'EOF'
# Channel map for the update engine (plugins/loom-maintenance/scripts/update-loom.sh).
# It says which paths the harness owns, which an adopted install never receives,
# which are renamed on adoption and which are merged in place. Read by
# update-loom.sh from the upstream copy first, then from this file at HEAD, then
# from a built-in copy that equals this file.
#
# GENERATED from packaging/adopt/payload-manifest.txt (the adopt installer payload
# manifest) by .logic-loom/scripts/bash/build-update-channels.sh. Do not hand edit
# it; edit the manifest and run the generator with --write. The generator's --check
# (run at /promote and in CI) fails when they differ.
#
# Grammar (one row per line; # starts a comment; blank lines are ignored):
#   manifest-version = <n>
#   harness = <path> :: <group>      a harness-owned path: a directory prefix or one
#                                    file. <group> is the adopt payload group an
#                                    adopted install records in its receipt, so a
#                                    path whose group is not installed there is
#                                    adopter-owned. .claude/hooks is group hooks,
#                                    everything else is group harness unless the
#                                    manifest row names another group.
#   adopt-exclude = <pattern>        never installed into an adopted repo. A plain
#                                    path matches itself and everything under it. A
#                                    trailing / matches only what is under it. A
#                                    pattern may use shell * wildcards, which also
#                                    cross / (features/*/ is every sub-directory of
#                                    features/, not features/README.md).
#   rename = <upstream path> :: <adopted path>
#   merge = <path>                   changed in place in an adopted repo, so it is
#                                    always held when both sides changed.
manifest-version = 1
EOF

# manifest -> normalised rows: kind TAB a TAB b
awk '
  { sub(/\r$/, ""); sub(/[ \t]*#.*$/, "") }
  /^[ \t]*$/ { next }
  {
    k = $0; sub(/:.*/, "", k)
    v = substr($0, length(k) + 2)
    sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v)
    a = v; b = ""
    n = index(v, " :: ")
    if (n > 0) { a = substr(v, 1, n - 1); b = substr(v, n + 4); sub(/[ \t]+$/, "", a); sub(/^[ \t]+/, "", b) }
    if (k == "include" || k == "exclude" || k == "rename" || k == "merge" || k == "author") print k "\t" a "\t" b
    else if (k == "defer") print "defer\t" a "\t" b
    else print "unknown\t" $0 "\t"
  }
' "$root/$MAN_REL" > "$tmp/rows"

if awk -F'\t' '$1 == "defer"' "$tmp/rows" | grep -q .; then
  echo 'error the payload manifest still has a defer: row (an undecided path); settle it first:' >&2
  awk -F'\t' '$1 == "defer" { print "  defer: " $2 }' "$tmp/rows" >&2
  exit 2
fi
if awk -F'\t' '$1 == "unknown"' "$tmp/rows" | grep -q .; then
  echo 'error the payload manifest has a row with no known verb:' >&2
  awk -F'\t' '$1 == "unknown" { print "  " $2 }' "$tmp/rows" >&2
  exit 2
fi

# `#@group <name> :: <bundle>` directives (comments to every other reader of the manifest):
# validated, never emitted (see the header)
grep '^#@' "$root/$MAN_REL" | tr -d '\r' > "$tmp/directives" || true
while IFS= read -r dl; do
  [ -n "$dl" ] || continue
  case $dl in
    '#@group '*) ;;
    *) echo "error unknown manifest directive: $dl" >&2; exit 2;;
  esac
  dv=${dl#'#@group '}
  case $dv in
    *' :: '*) ;;
    *) echo "error malformed #@group directive (want '#@group <name> :: <bundle-file>'): $dl" >&2; exit 2;;
  esac
  dname=${dv%% :: *}; dbun=${dv#* :: }
  dname=$(printf '%s' "$dname" | sed 's/^[ 	]*//; s/[ 	]*$//')
  dbun=$(printf '%s' "$dbun" | sed 's/^[ 	]*//; s/[ 	]*$//')
  if [ -z "$dname" ] || [ -z "$dbun" ]; then echo "error malformed #@group directive: $dl" >&2; exit 2; fi
  [ -f "$root/$dbun" ] || { echo "error #@group $dname: bundle file not found: $dbun" >&2; exit 2; }
  awk '
    { sub(/\r$/, "") }
    $1 ~ /^[0-9a-fA-F]+$/ && length($1) == 64 {
      p = substr($0, length($1) + 1); sub(/^[ \t]+/, "", p); sub(/^\*/, "", p)
      if (p != "") print p
    }' "$root/$dbun" > "$tmp/members"
  [ -s "$tmp/members" ] || { echo "error #@group $dname: $dbun lists no files" >&2; exit 2; }
done < "$tmp/directives"

{
  cat "$tmp/head"
  printf '\n'
  awk -F'\t' '$1 == "include" {
    g = $3
    if (g == "") g = ($2 == ".claude/hooks") ? "hooks" : "harness"
    print "harness = " $2 " :: " g
  }' "$tmp/rows"
  printf '\n'
  awk -F'\t' '$1 == "exclude" { print "adopt-exclude = " $2 }' "$tmp/rows"
  printf '\n'
  awk -F'\t' '$1 == "rename" { print "rename = " $2 " :: " $3 }' "$tmp/rows"
  printf '\n'
  awk -F'\t' '$1 == "merge" { print "merge = " $2 }' "$tmp/rows"
} > "$tmp/map"

case $mode in
  print) cat "$tmp/map";;
  write)
    mkdir -p "$root/$(dirname "$MAP_REL")" || exit 2
    cp "$tmp/map" "$root/$MAP_REL" || exit 2
    echo "wrote $MAP_REL";;
  check)
    if [ -f "$root/$MAP_REL" ] && cmp -s "$tmp/map" "$root/$MAP_REL"; then
      echo "ok $MAP_REL is current with $MAN_REL"
      exit 0
    fi
    echo "stale $MAP_REL differs from what $MAN_REL generates; run: sh .logic-loom/scripts/bash/build-update-channels.sh --write" >&2
    exit 1;;
esac
exit 0
