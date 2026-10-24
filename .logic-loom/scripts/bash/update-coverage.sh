#!/bin/sh
# update-coverage.sh -- the /update-loom coverage gate (design 5). MAINTAINER-ONLY:
# stripped from the shipped tree (template-strip-manifest.txt).
#
# Every file a release changes for an adopter has to be named by an improvement note,
# or it reaches them with nothing to say what it is for. This computes what a release
# would SHIP -- <last release tag>..<source ref>, measured AFTER the release pipeline
# (sanitize-for-template.sh, strip-harness-dev.sh, history-scrub.sh) -- and subtracts
# everything the notes in plugins/loom-maintenance/updates/<release>/ newer than that
# tag name in `touches`, `adds` or `removes` (the @channel suffix stripped; a row that
# names a directory covers everything under it).
#
# Usage: sh .logic-loom/scripts/bash/update-coverage.sh [--warn] [--root DIR]
#                                                        [--from TAG] [--to REF] [--worktree]
#   --root DIR   the repository to measure (default: this one)
#   --from TAG   the last release (default: the highest-versioned vX.Y.Z tag -- a -rc or
#                -beta tag is not a release; release tags are snapshots of the public
#                branch, not ancestors of dev-main). `from=` heads the output.
#   --to REF     the source ref (default HEAD); read with `git archive`, never the work tree
#   --worktree   measure the work tree instead (tracked + untracked, not ignored), so
#                work that is not committed yet is counted. Without it (and without
#                an explicit --to) a dirty tree is exit 2: it would be left out silently
#   --notes-dir DIR  overlay DIR (laid out like the notes tree, <release>/<note>.md) onto the
#                notes in the measured copy, so a DRAFT note can be proved before it is placed
#   --warn       print the findings but exit 0 (a PR warning; promote runs without it)
#
# Output: `from=<tag> to=<ref> changed=<n> exempt=<n>`, then one `uncovered <path>` per
# gap, then `ok covered=<n>` (exit 0) or `fail uncovered=<n> covered=<n>` (exit 1).
# Exit 2: the release could not be measured (no tag, bad ref, a dirty tree without
# --worktree, a pipeline step failed). With --warn that is exit 0 plus a
# `::warning::` annotation line, so a PR run that measured nothing is not silent.
#
# Stamp-only: a file bump-version.sh writes (its SITES list is read, not hardcoded) whose
# only difference from the tag is the old/new version string is exempt: `stamp-only <path>`.
# So is such a file whose only OTHER difference is exactly one added `| X.Y.Z |` table row
# for this release (the Version-History row /promote adds after the local run, before CI).
#
# Exempt, never counted: .sdd-sync-ref and .logic-loom/config/framework-upstream.conf
# (release-stamped) and plugins/loom-maintenance/updates/** (the upstream-owned notes
# tree). A directory under plugins/ that the release deletes needs a `removes` row for
# the directory itself, not just for the files in it.
#
# Everything runs in a throwaway COPY. The repository is only read; this script runs
# no mutating git (git init/add happen inside the temp copy, as tests/update-loom/
# notes-lib.sh does). POSIX sh + awk; tar and git.
set -u

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR 2>/dev/null || true

NOTES_REL=plugins/loom-maintenance/updates
EXEMPT_PATHS='.sdd-sync-ref
.logic-loom/config/framework-upstream.conf'
EXEMPT_PREFIXES='plugins/loom-maintenance/updates/'

mode=fail
root=
from=
to=HEAD
worktree=0
to_explicit=0
notes_overlay=
while [ $# -gt 0 ]; do
  case $1 in
    --warn) mode=warn;;
    --notes-dir) shift; [ $# -gt 0 ] || { echo 'error --notes-dir needs a directory' >&2; exit 2; }; notes_overlay=$1;;
    --worktree) worktree=1;;
    --root) shift; [ $# -gt 0 ] || { echo 'error --root needs a directory' >&2; exit 2; }; root=$1;;
    --from) shift; [ $# -gt 0 ] || { echo 'error --from needs a tag' >&2; exit 2; }; from=$1;;
    --to) shift; [ $# -gt 0 ] || { echo 'error --to needs a ref' >&2; exit 2; }; to=$1; to_explicit=1;;
    *) echo "error unknown argument: $1" >&2; exit 2;;
  esac
  shift
done
if [ -z "$root" ]; then
  root=$(CDPATH= cd -- "$(dirname -- "$0")/../../.." && pwd) || exit 2
fi
[ -d "$root" ] || { echo "error not a directory: $root" >&2; exit 2; }

# A measurement that cannot be made must not read as a pass.
finish_unmeasured() { # MESSAGE
  echo "error $1" >&2
  if [ "$mode" = warn ]; then
    echo "warn coverage could not be measured: $1"
    # a GitHub Actions annotation, so a PR run that measured nothing says so on the PR
    echo "::warning::update-coverage did not measure this change: $1"
    exit 0
  fi
  exit 2
}

git -C "$root" rev-parse --git-dir >/dev/null 2>&1 || finish_unmeasured "not a git repository: $root"
git -C "$root" rev-parse -q --verify "$to^{commit}" >/dev/null 2>&1 || finish_unmeasured "unknown ref: $to"

if [ -z "$from" ]; then
  # Release tags are single-parent snapshots of the public branch, not ancestors of
  # dev-main, so "newest" is by version, not by reachability.
  # Only vX.Y.Z is a release: a -rc1 / -beta tag, or vNext, is not "the last release".
  from=$(git -C "$root" tag --list 'v*' --sort=-v:refname 2>/dev/null | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -n 1)
  [ -n "$from" ] || finish_unmeasured "no vX.Y.Z release tag exists in $root (a clone without tags?)"
fi
git -C "$root" rev-parse -q --verify "$from^{tree}" >/dev/null 2>&1 || finish_unmeasured "unknown release tag: $from"
tagver=${from#v}

# A committed range is what is measured, so uncommitted work would be silently left out
# of the answer. Refuse to answer for it unless --worktree says that is the point, or
# --to names the ref to read (CI does: it checks out a commit and says which).
if [ "$worktree" = 0 ] && [ "$to_explicit" = 0 ]; then
  head_sha=$(git -C "$root" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null) || head_sha=
  to_sha=$(git -C "$root" rev-parse -q --verify "$to^{commit}" 2>/dev/null) || to_sha=
  if [ -n "$head_sha" ] && [ "$head_sha" = "$to_sha" ]; then
    dirty=$(git -C "$root" status --porcelain --untracked-files=normal 2>/dev/null | head -n 1)
    [ -z "$dirty" ] || finish_unmeasured "the work tree has uncommitted changes that $to does not include (e.g. $dirty); commit them, or pass --worktree to measure the work tree"
  fi
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/update-coverage.XXXXXX") || exit 2
if [ -n "${LOOM_COVERAGE_KEEP:-}" ]; then
  echo "note keeping the work copy at $tmp" >&2   # debugging only
else
  trap 'rm -rf "$tmp"' EXIT
fi
src=$tmp/src
mkdir -p "$src" "$tmp/tools"

# ---- 1. the source tree, as a copy
if [ "$worktree" = 1 ]; then
  ( cd "$root" && git ls-files --cached --others --exclude-standard ) | while IFS= read -r f; do
    if [ -e "$root/$f" ] || [ -L "$root/$f" ]; then printf '%s\n' "$f"; fi
  done > "$tmp/files.lst"
  tar -C "$root" -T "$tmp/files.lst" -cf - | tar -x -C "$src" || finish_unmeasured 'could not copy the work tree'
  to_label=worktree
else
  git -C "$root" archive --format=tar "$to" | tar -x -C "$src" || finish_unmeasured "could not read $to"
  to_label=$to
fi

# ---- 2. the release pipeline, inside the copy. The scrubber is stripped by the
# pipeline itself, so a preserved copy of it is taken first.
sc=$src/.logic-loom/scripts/bash
# bump-version.sh is maintainer-only (stripped), so its stamp-site list is read now.
[ -f "$sc/bump-version.sh" ] && cp "$sc/bump-version.sh" "$tmp/tools/bump-version.sh"
for f in history-scrub.sh history-scrub-rules.json; do
  [ -f "$sc/$f" ] && cp "$sc/$f" "$tmp/tools/$f"
done
(
  cd "$src" || exit 1
  git -C "$src" init -q || exit 1
  # -f: the copy holds only what a checkout would hold, so a tracked file under a
  # gitignored directory (plugins/loom-memory/working/.gitkeep) must stay visible
  git -C "$src" add -A -f || exit 1
  if [ -f .logic-loom/scripts/bash/sanitize-for-template.sh ]; then
    bash .logic-loom/scripts/bash/sanitize-for-template.sh || exit 1
  fi
  if [ -f .logic-loom/scripts/bash/strip-harness-dev.sh ]; then
    bash .logic-loom/scripts/bash/strip-harness-dev.sh || exit 1
  fi
  if [ -f "$tmp/tools/history-scrub.sh" ]; then
    LOOM_SCRUB_ROOT="$src" bash "$tmp/tools/history-scrub.sh" || exit 1
  fi
  rm -f .git/index
  git -C "$src" add -A -f || exit 1
) > "$tmp/pipeline.log" 2>&1 || { tail -n 5 "$tmp/pipeline.log" >&2; finish_unmeasured 'the release pipeline failed inside the copy'; }

# ---- 3. path<TAB>mode<TAB>blob for the last release and for what would ship
git -C "$root" -c core.quotepath=false ls-tree -r "$from" 2>/dev/null \
  | awk -F'\t' '{ split($1, a, " "); if (a[2] == "blob") print $2 "\t" a[1] "\t" a[3] }' \
  | LC_ALL=C sort > "$tmp/old.tsv"
git -C "$src" -c core.quotepath=false ls-files -s 2>/dev/null \
  | awk -F'\t' '{ split($1, a, " "); print $2 "\t" a[1] "\t" a[2] }' \
  | LC_ALL=C sort > "$tmp/new.tsv"
[ -s "$tmp/new.tsv" ] || finish_unmeasured 'the release pipeline left an empty tree'

# changed = added, modified (blob or mode), or deleted
awk -F'\t' '
  FNR == NR { old[$1] = $2 "\t" $3; next }
  { seen[$1] = 1; if (!($1 in old) || old[$1] != $2 "\t" $3) print $1 }
  END { for (p in old) if (!(p in seen)) print p }
' "$tmp/old.tsv" "$tmp/new.tsv" | LC_ALL=C sort > "$tmp/changed.lst"

# ---- 3b. stamp-only: a file bump-version.sh writes whose ONLY difference from the
# last release is the version string (old and new both normalised) needs no note.
# The file list is read from bump-version.sh's SITES, never hardcoded here.
: > "$tmp/stamp-only.lst"
if [ -f "$tmp/tools/bump-version.sh" ]; then
  grep -o "^[ 	]*('[^']*'," "$tmp/tools/bump-version.sh" | sed "s/^[^']*'//; s/',\$//" | LC_ALL=C sort -u > "$tmp/stamp-sites.lst"
  newver=$(sed -n 's/^[ 	]*"version":[ 	]*"\([0-9][0-9.]*\)".*/\1/p' "$src/package.json" 2>/dev/null | head -n 1)
  if [ -n "$newver" ] && [ -s "$tmp/stamp-sites.lst" ]; then
    esc() { printf '%s' "$1" | sed 's/\./\\./g'; }
    ov=$(esc "$tagver"); nv=$(esc "$newver")
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      grep -qxF -- "$f" "$tmp/stamp-sites.lst" || continue
      [ -f "$src/$f" ] || continue
      git -C "$root" cat-file -e "$from:$f" 2>/dev/null || continue
      git -C "$root" cat-file blob "$from:$f" 2>/dev/null | sed "s/$ov/@VER@/g; s/$nv/@VER@/g" > "$tmp/st.old"
      sed "s/$ov/@VER@/g; s/$nv/@VER@/g" "$src/$f" > "$tmp/st.new"
      if cmp -s "$tmp/st.old" "$tmp/st.new"; then printf '%s\n' "$f" >> "$tmp/stamp-only.lst"; continue; fi
      # The one other delta a release makes to a stamp file: /promote adds this release's
      # Version-History row (prose, so bump-version.sh cannot write it) AFTER the local
      # coverage run and BEFORE the CI gate. Exempt exactly that: nothing removed, exactly
      # one line added, and it is a `| <this release> |` table row.
      diff "$tmp/st.old" "$tmp/st.new" > "$tmp/st.diff" 2>/dev/null
      [ "$(grep -c '^<' "$tmp/st.diff")" = 0 ] || continue
      [ "$(grep -c '^>' "$tmp/st.diff")" = 1 ] || continue
      grep -q '^> | @VER@ |' "$tmp/st.diff" || continue
      grep -q "^| $nv |" "$src/$f" && printf '%s\n' "$f" >> "$tmp/stamp-only.lst"
    done < "$tmp/changed.lst"
  fi
fi

# a plugins/<x>/ directory that no longer exists at all
awk -F'\t' '
  FNR == NR { split($1, s, "/"); if (s[1] == "plugins" && s[3] != "") have[s[2]] = 1; next }
  { split($1, s, "/"); if (s[1] == "plugins" && s[3] != "" && !(s[2] in have) && !(s[2] in said)) { said[s[2]] = 1; print "plugins/" s[2] } }
' "$tmp/new.tsv" "$tmp/old.tsv" | LC_ALL=C sort > "$tmp/deleted-plugins.lst"

if [ -n "$notes_overlay" ]; then
  [ -d "$notes_overlay" ] || finish_unmeasured "not a directory: $notes_overlay"
  mkdir -p "$src/$NOTES_REL" && cp -R "$notes_overlay"/. "$src/$NOTES_REL"/ || finish_unmeasured 'could not overlay --notes-dir'
fi

# ---- 4. the notes newer than the last release
: > "$tmp/rows.tsv"
if [ -d "$src/$NOTES_REL" ]; then
  ( cd "$src/$NOTES_REL" && for d in *; do [ -d "$d" ] && printf '%s\n' "$d"; done ) \
    | awk -v tag="$tagver" '
        function ver(s, a) { split(s, a, "."); return a[1] * 1000000000000 + a[2] * 1000000 + a[3] }
        /^[0-9]+\.[0-9]+\.[0-9]+$/ { if (ver($0) > ver(tag)) print }
        ' > "$tmp/newer.lst"
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    for n in "$src/$NOTES_REL/$rel"/*.md; do
      [ -f "$n" ] || continue
      awk -v sq="'" '
        function clean(item) {
          sub(/^[ \t]+-[ \t]*/, "", item)
          sub(/[ \t]+$/, "", item)
          if (item ~ /^".*"$/ || (substr(item, 1, 1) == sq && substr(item, length(item), 1) == sq && length(item) >= 2)) item = substr(item, 2, length(item) - 2)
          sub(/[ \t]+@(both|template|adopted)$/, "", item)
          while (item ~ /^\.\//) item = substr(item, 3)
          while (item ~ /.\/$/) item = substr(item, 1, length(item) - 1)
          return item
        }
        { sub(/\r$/, "") }
        NR == 1 && $0 != "---" { exit }
        NR > 1 && $0 == "---" { exit }
        NR == 1 { next }
        /^[A-Za-z][A-Za-z0-9_-]*:/ {
          k = $0; sub(/:.*/, "", k)
          cur = (k == "touches" || k == "adds" || k == "removes") ? k : ""
          next
        }
        cur != "" && /^[ \t]+-[ \t]/ { r = clean($0); if (r != "") print cur "\t" r }
      ' "$n" >> "$tmp/rows.tsv"
    done
  done < "$tmp/newer.lst"
fi

# ---- 5. subtract
{ printf '%s\n' "$EXEMPT_PATHS"; cat "$tmp/stamp-only.lst"; } > "$tmp/exempt.lst"
awk -F'\t' -v prefixes="$EXEMPT_PREFIXES" '
  BEGIN { np = split(prefixes, pre, "\n") }
  FILENAME == ARGV[1] { ex[$0] = 1; next }
  FILENAME == ARGV[2] { rows[++nr] = $2; next }
  {
    p = $0
    isx = (p in ex)
    for (i = 1; i <= np && !isx; i++) if (pre[i] != "" && index(p, pre[i]) == 1) isx = 1
    if (isx) { print "exempt\t" p; next }
    for (i = 1; i <= nr; i++) {
      r = rows[i]
      if (p == r || index(p, r "/") == 1) { print "covered\t" p; next }
    }
    print "uncovered\t" p
  }
' "$tmp/exempt.lst" "$tmp/rows.tsv" "$tmp/changed.lst" > "$tmp/result.tsv"

# deleted plugin directories need a removes row for the directory
: > "$tmp/dirs.out"
while IFS= read -r d; do
  [ -n "$d" ] || continue
  awk -F'\t' -v d="$d" '
    $1 == "removes" { r = $2; if (d == r || index(d, r "/") == 1) found = 1 }
    END { exit found ? 0 : 1 }
  ' "$tmp/rows.tsv" || printf '%s\n' "$d" >> "$tmp/dirs.out"
done < "$tmp/deleted-plugins.lst"

changed=$(wc -l < "$tmp/changed.lst" | tr -d ' ')
exempt=$(awk -F'\t' '$1 == "exempt"' "$tmp/result.tsv" | wc -l | tr -d ' ')
covered=$(awk -F'\t' '$1 == "covered"' "$tmp/result.tsv" | wc -l | tr -d ' ')
printf 'from=%s to=%s changed=%s exempt=%s\n' "$from" "$to_label" "$changed" "$exempt"

{
  awk -F'\t' '$1 == "uncovered" { print $2 }' "$tmp/result.tsv"
  awk '{ print $0 " (a deleted plugin directory needs a removes row naming the directory)" }' "$tmp/dirs.out"
} | LC_ALL=C sort > "$tmp/gaps.lst"
gaps=$(grep -c . "$tmp/gaps.lst" || true)
sed 's/^/stamp-only /' "$tmp/stamp-only.lst"
[ -s "$tmp/gaps.lst" ] && sed 's/^/uncovered /' "$tmp/gaps.lst"

if [ "${gaps:-0}" -gt 0 ]; then
  printf 'fail uncovered=%s covered=%s\n' "$gaps" "$covered"
  [ "$mode" = warn ] && exit 0
  exit 1
fi
printf 'ok covered=%s\n' "$covered"
exit 0
