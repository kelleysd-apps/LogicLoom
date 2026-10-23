#!/bin/sh
# Check for note memory-retrieval: keyword-backend.sh scores by query-keyword coverage and
# reports coverage (not density) as the score; keyword-backend.sh and bm25-search.sh both
# search .brain/wiki and resolve the memory backend; both parse as bash.
# Contract: REPO_ROOT exported, cwd = REPO_ROOT. Exit 0 = holds; exit 0 with a last line
# skip= = not applicable; non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
kw="$root/plugins/loom-memory/lib/keyword-backend.sh"
bm="$root/plugins/loom-memory/lib/bm25-search.sh"
bad=

if [ ! -f "$kw" ] && [ ! -f "$bm" ]; then
  printf 'skip=this copy has no loom-memory search libraries\n'
  exit 0
fi

has() { grep -F -- "$2" "$1" >/dev/null 2>&1; }

if [ -f "$kw" ]; then
  # the coverage term: distinct matched keywords over the query's keywords
  if ! grep -E 'coverage[[:space:]]*=[[:space:]]*matched\[[A-Za-z_]+\][[:space:]]*/[[:space:]]*total' "$kw" >/dev/null 2>&1; then
    bad="$bad plugins/loom-memory/lib/keyword-backend.sh(no-coverage-term)"
  fi
  # the reported score is the coverage, so density cannot lift a result over the threshold
  if ! has "$kw" 'format_search_result "$coverage"'; then
    bad="$bad plugins/loom-memory/lib/keyword-backend.sh(score-is-not-coverage)"
  fi
  if ! has "$kw" '.brain/wiki'; then
    bad="$bad plugins/loom-memory/lib/keyword-backend.sh(skips-.brain/wiki)"
  fi
  if ! has "$kw" 'resolve-memory-backend.sh'; then
    bad="$bad plugins/loom-memory/lib/keyword-backend.sh(ignores-memory-backend)"
  fi
fi

if [ -f "$bm" ]; then
  if ! has "$bm" '.brain/wiki'; then
    bad="$bad plugins/loom-memory/lib/bm25-search.sh(skips-.brain/wiki)"
  fi
  if ! has "$bm" 'resolve-memory-backend.sh'; then
    bad="$bad plugins/loom-memory/lib/bm25-search.sh(ignores-memory-backend)"
  fi
fi

# both must still parse as bash (skipped when this machine has no bash, which no hook could run on either)
if command -v bash >/dev/null 2>&1; then
  for f in "$kw" "$bm"; do
    [ -f "$f" ] || continue
    if ! bash -n "$f" >/dev/null 2>&1; then
      bad="$bad ${f#"$root"/}(does-not-parse)"
    fi
  done
fi

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=The memory search still ranks by how often one keyword appears or skips the wiki or your configured memory location:%s; take this update and it scores by keyword coverage and reads both.\n' "$bad"
exit 1
