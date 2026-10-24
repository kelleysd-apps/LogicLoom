#!/bin/sh
# Contract Tests: the /update-loom coverage gate (POSIX sh).
#
# .logic-loom/scripts/bash/update-coverage.sh computes what a release would ship
# (<last tag>..<source>, after the release pipeline) and fails on any changed path no
# improvement note in a NEWER release folder names. This suite proves it on throwaway
# git repositories: a covered change passes; an uncovered shipped file fails naming it;
# a file the pipeline strips never counts; the release stamps never count; a deleted
# plugin directory needs a `removes` row; a note in an OLDER release folder does not
# cover a new change; --warn prints but exits 0; no tag is exit 2.
set -u

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$here/../.." && pwd)
SH=${LOOM_TEST_SH:-/bin/sh}
GEN=$ROOT/.logic-loom/scripts/bash/update-coverage.sh

pass=0
fail=0
t_ok() { # NAME RC
  if [ "$2" = 0 ]; then pass=$((pass + 1)); printf 'PASS  %s\n' "$1"
  else fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; fi
}
has() { printf '%s\n' "$1" | grep -E -q -- "$2"; }
lacks() { ! printf '%s\n' "$1" | grep -E -q -- "$2"; }

if [ ! -f "$GEN" ]; then
  printf 'SKIP  no coverage gate in this tree (%s)\n' "${GEN#"$ROOT"/}"
  exit 0
fi
"$SH" -n "$GEN"
t_ok "gate parses under $SH" $?

tmp=$(mktemp -d "${TMPDIR:-/tmp}/coverage-t.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT

gg() { # DIR ARGS...
  gd=$1; shift
  git -C "$gd" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@" >/dev/null 2>&1
}

# A repository that is already released as v1.0.0: two plugins, a stamp, a stand-in for
# a maintainer-only file and a pipeline stub that strips it, the notes tree.
mk_released() { # -> prints DIR
  d=$(mktemp -d "$tmp/r.XXXXXX")
  mkdir -p "$d/plugins/p" "$d/plugins/q" "$d/.logic-loom/scripts/bash" "$d/.logic-loom/config" \
    "$d/plugins/loom-maintenance/updates/0.9.0"
  printf 'a\n' > "$d/plugins/p/a.txt"
  printf 'b\n' > "$d/plugins/p/b.txt"
  printf 'q\n' > "$d/plugins/q/q.txt"
  printf 'ref1\n' > "$d/.sdd-sync-ref"
  printf 'url1\n' > "$d/.logic-loom/config/framework-upstream.conf"
  cat > "$d/.logic-loom/scripts/bash/strip-harness-dev.sh" <<'EOF'
#!/bin/bash
cd "$(dirname "$0")/../../.." || exit 1
rm -f maintainer-only.txt .logic-loom/scripts/bash/bump-version.sh
EOF
  printf -- '---\nid: old\ntouches:\n  - plugins/p/a.txt @both\nadds: []\nremoves: []\n---\nold\n' \
    > "$d/plugins/loom-maintenance/updates/0.9.0/old.md"
  git -C "$d" init -q 2>/dev/null
  gg "$d" add -A
  gg "$d" commit -q -m release
  gg "$d" tag v1.0.0
  # the maintainer-only file exists on the dev side only: the tag is the stripped tree
  printf 'maintainer\n' > "$d/maintainer-only.txt"
  gg "$d" add -A
  gg "$d" commit -q -m dev-only
  printf '%s\n' "$d"
}

note() { # DIR RELEASE ID touches|adds|removes ROW...
  nd=$1; nr=$2; ni=$3; nk=$4; shift 4
  mkdir -p "$nd/plugins/loom-maintenance/updates/$nr"
  {
    printf -- '---\nid: %s\ntouches:\n' "$ni"
    if [ "$nk" = touches ]; then for r in "$@"; do printf '  - %s\n' "$r"; done; else printf '  - plugins/p/a.txt @both\n'; fi
    printf 'adds:\n'
    if [ "$nk" = adds ]; then for r in "$@"; do printf '  - %s\n' "$r"; done; else printf '  []\n'; fi
    printf 'removes:\n'
    if [ "$nk" = removes ]; then for r in "$@"; do printf '  - %s\n' "$r"; done; else printf '  []\n'; fi
    printf -- '---\nbody\n'
  } > "$nd/plugins/loom-maintenance/updates/$nr/$ni.md"
}

commit() { gg "$1" add -A; gg "$1" commit -q -m change; }

run() { # DIR [ARGS...]
  rd=$1; shift
  OUT=$("$SH" "$GEN" --root "$rd" "$@" 2>&1)
  RC=$?; [ -n "${COV_DEBUG:-}" ] && printf "%s\n--\n" "$OUT"
}

# --- 1. a covered change passes
d=$(mk_released)
printf 'a2\n' > "$d/plugins/p/a.txt"
note "$d" 1.1.0 n1 touches 'plugins/p/a.txt @both'
commit "$d"
run "$d"
t_ok "covered: exit 0" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
has "$OUT" '^ok covered=1$'; t_ok "covered: reports ok covered=1" $?
has "$OUT" '^from=v1.0.0 '; t_ok "covered: measures from the newest tag" $?

# --- 2. an uncovered shipped file fails and is named
d=$(mk_released)
printf 'a2\n' > "$d/plugins/p/a.txt"
printf 'b2\n' > "$d/plugins/p/b.txt"
note "$d" 1.1.0 n1 touches 'plugins/p/a.txt @both'
commit "$d"
run "$d"
t_ok "uncovered: exit 1" "$([ "$RC" = 1 ] && echo 0 || echo 1)"
has "$OUT" '^uncovered plugins/p/b\.txt$'; t_ok "uncovered: names plugins/p/b.txt" $?
lacks "$OUT" '^uncovered plugins/p/a\.txt'; t_ok "uncovered: does not name the covered file" $?
has "$OUT" '^fail uncovered=1 covered=1$'; t_ok "uncovered: result line counts" $?

# --- 3. --warn prints the gap but exits 0
run "$d" --warn
t_ok "warn: exit 0" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
has "$OUT" '^uncovered plugins/p/b\.txt$'; t_ok "warn: still names the gap" $?

# --- 4. a file the pipeline strips never counts
d=$(mk_released)
printf 'maintainer2\n' > "$d/maintainer-only.txt"
printf 'a2\n' > "$d/plugins/p/a.txt"
note "$d" 1.1.0 n1 touches 'plugins/p/a.txt'
commit "$d"
run "$d"
t_ok "stripped: exit 0" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
lacks "$OUT" 'maintainer-only'; t_ok "stripped: the maintainer-only file is not mentioned" $?
has "$OUT" '^ok covered=1$'; t_ok "stripped: only the shipped change is counted" $?

# --- 5. the release stamps and the notes tree are exempt
d=$(mk_released)
printf 'ref2\n' > "$d/.sdd-sync-ref"
printf 'url2\n' > "$d/.logic-loom/config/framework-upstream.conf"
note "$d" 1.1.0 n1 touches 'plugins/p/a.txt'
commit "$d"
run "$d"
t_ok "exempt: exit 0" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
has "$OUT" '^ok covered=0$'; t_ok "exempt: stamps and notes count for nothing" $?
has "$OUT" ' exempt=3$'; t_ok "exempt: the stamps and the new note are tallied as exempt" $?

# --- 6. a deleted plugin directory without a removes row fails; with one it passes
d=$(mk_released)
rm -rf "$d/plugins/q"
note "$d" 1.1.0 n1 touches 'plugins/q/q.txt @both'
commit "$d"
run "$d"
t_ok "deleted dir, no removes row: exit 1" "$([ "$RC" = 1 ] && echo 0 || echo 1)"
has "$OUT" '^uncovered plugins/q '; t_ok "deleted dir, no removes row: names plugins/q" $?
d=$(mk_released)
rm -rf "$d/plugins/q"
note "$d" 1.1.0 n1 removes 'plugins/q @both'
commit "$d"
run "$d"
t_ok "deleted dir with a removes row: exit 0" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
has "$OUT" '^ok covered=1$'; t_ok "deleted dir with a removes row: the file is covered by the directory" $?

# --- 7. a note in an OLDER release folder does not cover a new change
d=$(mk_released)
printf 'b2\n' > "$d/plugins/p/b.txt"
note "$d" 0.9.0 late touches 'plugins/p/b.txt @both'
commit "$d"
run "$d"
t_ok "older folder: exit 1" "$([ "$RC" = 1 ] && echo 0 || echo 1)"
has "$OUT" '^uncovered plugins/p/b\.txt$'; t_ok "older folder: the change is still uncovered" $?
# ... and a note at the tag's own version is not newer either
d=$(mk_released)
printf 'b2\n' > "$d/plugins/p/b.txt"
note "$d" 1.0.0 same touches 'plugins/p/b.txt'
commit "$d"
run "$d"
t_ok "same-version folder: not newer, exit 1" "$([ "$RC" = 1 ] && echo 0 || echo 1)"

# --- 8. a directory row covers its children; an adds row covers a new file
d=$(mk_released)
printf 'a2\n' > "$d/plugins/p/a.txt"
printf 'b2\n' > "$d/plugins/p/b.txt"
printf 'new\n' > "$d/plugins/p/c.txt"
note "$d" 1.1.0 n1 touches 'plugins/p/ @both'
commit "$d"
run "$d"
t_ok "directory row: covers everything under it" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
d=$(mk_released)
printf 'new\n' > "$d/plugins/p/c.txt"
note "$d" 1.1.0 n1 adds 'plugins/p/c.txt @template'
commit "$d"
run "$d"
t_ok "adds row with a channel suffix: covers the new file" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
# a row that only shares a prefix with a path does not cover it
d=$(mk_released)
printf 'x\n' > "$d/plugins/p/a.txt.bak"
note "$d" 1.1.0 n1 touches 'plugins/p/a.txt'
commit "$d"
run "$d"
t_ok "a row does not cover a longer file name" "$([ "$RC" = 1 ] && echo 0 || echo 1)"

# --- 9. --from / --to, and no tag at all
d=$(mk_released)
printf 'b2\n' > "$d/plugins/p/b.txt"
commit "$d"
run "$d" --from v1.0.0 --to HEAD
t_ok "explicit --from/--to: measures the same range" "$([ "$RC" = 1 ] && echo 0 || echo 1)"
run "$d" --from v9.9.9
t_ok "unknown --from tag: exit 2" "$([ "$RC" = 2 ] && echo 0 || echo 1)"
nt=$(mktemp -d "$tmp/r.XXXXXX")
printf 'x\n' > "$nt/f"
git -C "$nt" init -q 2>/dev/null; gg "$nt" add -A; gg "$nt" commit -q -m c
run "$nt"
t_ok "no release tag: exit 2, not a pass" "$([ "$RC" = 2 ] && echo 0 || echo 1)"

# --- 9b. a pre-release tag is not a release: only vX.Y.Z tags are measured from
d=$(mk_released)
printf 'b2\n' > "$d/plugins/p/b.txt"
commit "$d"
gg "$d" tag v2.0.0-rc1
gg "$d" tag v1.5.0-beta.2
gg "$d" tag v1.0.0-rc1
gg "$d" tag vNext
run "$d"
has "$OUT" '^from=v1\.0\.0 '; t_ok "tags: -rc/-beta/non-numeric tags are ignored, from= is the newest vX.Y.Z" $?
d=$(mk_released)
gg "$d" tag v2.0.0-rc1
run "$d" --warn
has "$OUT" '^from=v1\.0\.0 '; t_ok "tags: from= is printed on the result line" $?
# only pre-release tags -> there is no release to measure from
nr=$(mktemp -d "$tmp/r.XXXXXX")
printf 'x\n' > "$nr/f"; git -C "$nr" init -q 2>/dev/null; gg "$nr" add -A; gg "$nr" commit -q -m c; gg "$nr" tag v1.0.0-rc1
run "$nr"
t_ok "tags: only a pre-release tag is no release (exit 2)" "$([ "$RC" = 2 ] && echo 0 || echo 1)"
run "$nr" --warn
t_ok "no release, --warn: exit 0" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
has "$OUT" '^::warning::'; t_ok "no release, --warn: a ::warning:: annotation, not a silent pass" $?
run "$nr" --from v1.0.0-rc1 --worktree
has "$OUT" '^from=v1\.0\.0-rc1 '; t_ok "tags: an explicit --from may name any tag" $?

# --- 10. --worktree counts work that is not committed yet
d=$(mk_released)
printf 'b2\n' > "$d/plugins/p/b.txt"
run "$d"
t_ok "dirty tree without --worktree: exit 2 (cannot measure), not a pass" "$([ "$RC" = 2 ] && echo 0 || echo 1)"
has "$OUT" 'uncommitted'; t_ok "dirty tree: says why and names --worktree" $?
has "$OUT" '--worktree'; t_ok "dirty tree: points at --worktree" $?
run "$d" --warn
t_ok "dirty tree with --warn: exit 0" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
has "$OUT" '^::warning::'; t_ok "dirty tree with --warn: prints a ::warning:: annotation" $?
run "$d" --to v1.0.0
t_ok "dirty tree but --to a tag: measured (the work tree is not what is read)" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
run "$d" --to HEAD
t_ok "dirty tree but an explicit --to HEAD: measured (CI names the ref it checked out)" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
lacks "$OUT" 'b\.txt'; t_ok "explicit --to HEAD: the uncommitted file is not counted" $?
dq=$(mk_released); printf 'u\n' > "$dq/untracked.txt"
run "$dq"
t_ok "an untracked file also makes the tree dirty: exit 2" "$([ "$RC" = 2 ] && echo 0 || echo 1)"
run "$d" --worktree
t_ok "--worktree: counts the uncommitted change" "$([ "$RC" = 1 ] && echo 0 || echo 1)"

# --- 11. the repository is only read
d=$(mk_released)
printf 'b2\n' > "$d/plugins/p/b.txt"
before=$(git -C "$d" status --porcelain 2>/dev/null; git -C "$d" rev-parse HEAD)
run "$d" --worktree
after=$(git -C "$d" status --porcelain 2>/dev/null; git -C "$d" rev-parse HEAD)
[ "$before" = "$after" ]; t_ok "the measured repository is left untouched" $?

# --- 12. stamp-only: a file bump-version.sh writes, changed only by the version
mk_stamp() { # -> DIR with a bump-version.sh listing stamp.txt and package.json
  d=$(mk_released)
  printf '{\n  "version": "1.0.0"\n}\n' > "$d/package.json"
  printf '%s' "${STAMP_BODY:-Framework v1.0.0 here
fixed line
}" > "$d/stamp.txt"
  rm -f "$d/maintainer-only.txt"   # the tag is the stripped tree
  gg "$d" add -A; gg "$d" commit -q -m stamps; gg "$d" tag -f v1.0.0
  printf 'maintainer\n' > "$d/maintainer-only.txt"
  # bump-version.sh is maintainer-only: present on the dev side, stripped by the pipeline
  printf "SITES = [\n    ('stamp.txt', r'x'),\n    ('package.json', r'y'),\n]\n" > "$d/.logic-loom/scripts/bash/bump-version.sh"
  printf '{\n  "version": "1.1.0"\n}\n' > "$d/package.json"
  printf '%s\n' "$d"
}
d=$(mk_stamp)
printf 'Framework v1.1.0 here\nfixed line\n' > "$d/stamp.txt"
commit "$d"
run "$d"
t_ok "stamp-only: exit 0" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
has "$OUT" '^stamp-only stamp\.txt$'; t_ok "stamp-only: stamp.txt is reported" $?
has "$OUT" '^stamp-only package\.json$'; t_ok "stamp-only: package.json is reported" $?
d=$(mk_stamp)
printf 'Framework v1.1.0 here\nCHANGED line\n' > "$d/stamp.txt"
commit "$d"
run "$d"
t_ok "stamp plus a real change: exit 1" "$([ "$RC" = 1 ] && echo 0 || echo 1)"
has "$OUT" '^uncovered stamp\.txt$'; t_ok "stamp plus a real change: still uncovered" $?
d=$(mk_stamp)
printf 'Framework v1.1.0 here\nfixed line\n' > "$d/stamp.txt"
printf 'other\n' > "$d/other.txt"
commit "$d"
run "$d"
has "$OUT" '^uncovered other\.txt$'; t_ok "a file bump-version.sh does not write is not exempt" $?

# --- 12b. the release's own Version-History row: /promote adds it after the local
# coverage step and before the CI gate, so exactly one added `| X.Y.Z |` table row in a
# stamp site is part of the stamp. Anything else added is not.
HIST_OLD='Framework v1.0.0 here
| Version | Date | Changes |
|---------|------|---------|
| 1.0.0 | 2026-01-01 | first release |
'
mk_hist() { STAMP_BODY=$HIST_OLD mk_stamp; }
d=$(mk_hist)
printf 'Framework v1.1.0 here\n| Version | Date | Changes |\n|---------|------|---------|\n| 1.1.0 | 2026-02-01 | the **new** release, 1.0.0 -> 1.1.0 |\n| 1.0.0 | 2026-01-01 | first release |\n' > "$d/stamp.txt"
commit "$d"
run "$d"
t_ok "history row: stamp plus exactly one new X.Y.Z row is exempt, exit 0" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
has "$OUT" '^stamp-only stamp\.txt$'; t_ok "history row: stamp.txt is reported stamp-only" $?
d=$(mk_hist)
printf 'Framework v1.1.0 here\n| Version | Date | Changes |\n|---------|------|---------|\n| 1.1.0 | 2026-02-01 | x |\n| 1.0.0 | 2026-01-01 | first release |\nsneaky new line\n' > "$d/stamp.txt"
commit "$d"
run "$d"
t_ok "history row plus any other added line: exit 1" "$([ "$RC" = 1 ] && echo 0 || echo 1)"
has "$OUT" '^uncovered stamp\.txt$'; t_ok "history row plus any other added line: uncovered" $?
d=$(mk_hist)
printf 'Framework v1.1.0 here\n| Version | Date | Changes |\n|---------|------|---------|\n| 1.1.0 | 2026-02-01 | x |\n| 1.0.5 | 2026-02-01 | y |\n| 1.0.0 | 2026-01-01 | first release |\n' > "$d/stamp.txt"
commit "$d"
run "$d"
t_ok "two added rows: exit 1" "$([ "$RC" = 1 ] && echo 0 || echo 1)"
d=$(mk_hist)
printf 'Framework v1.1.0 here\n| Version | Date | Changes |\n|---------|------|---------|\n| 9.9.9 | 2026-02-01 | x |\n| 1.0.0 | 2026-01-01 | first release |\n' > "$d/stamp.txt"
commit "$d"
run "$d"
t_ok "an added row for a version that is not this release: exit 1" "$([ "$RC" = 1 ] && echo 0 || echo 1)"
d=$(mk_hist)
printf 'Framework v1.1.0 here\n| Version | Date | Changes |\n|---------|------|---------|\n| 1.1.0 | 2026-02-01 | x |\n| 1.0.0 | 2026-01-01 | first release, REWRITTEN |\n' > "$d/stamp.txt"
commit "$d"
run "$d"
t_ok "a new row plus an edit to an existing row: exit 1" "$([ "$RC" = 1 ] && echo 0 || echo 1)"
d=$(mk_hist)
printf 'Framework v1.1.0 here\n| Version | Date | Changes |\n|---------|------|---------|\n| 1.1.0 | 2026-02-01 | x |\n' > "$d/stamp.txt"
commit "$d"
run "$d"
t_ok "a new row and a deleted row: exit 1" "$([ "$RC" = 1 ] && echo 0 || echo 1)"
d=$(mk_hist)
printf 'Framework v1.1.0 here\n| Version | Date | Changes |\n|---------|------|---------|\n| 1.1.0 | 2026-02-01 | x |\n| 1.0.0 | 2026-01-01 | first release |\n' > "$d/stamp.txt"
printf 'x\n' > "$d/other.txt"
commit "$d"
run "$d"
has "$OUT" '^uncovered other\.txt$'; t_ok "history row: a different file is still uncovered" $?

# --- 13. --notes-dir overlays a draft note
d=$(mk_released)
printf 'b2\n' > "$d/plugins/p/b.txt"
commit "$d"
ov=$(mktemp -d "$tmp/ov.XXXXXX"); mkdir -p "$ov/1.1.0"
printf -- '---\nid: dr\ntouches:\n  - plugins/p/b.txt @both\nadds: []\nremoves: []\n---\nbody\n' > "$ov/1.1.0/dr.md"
run "$d"
t_ok "no draft: uncovered, exit 1" "$([ "$RC" = 1 ] && echo 0 || echo 1)"
run "$d" --notes-dir "$ov"
t_ok "--notes-dir: the draft note covers the change" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
run "$d" --notes-dir "$tmp/nonexistent"
t_ok "--notes-dir: a missing directory is exit 2" "$([ "$RC" = 2 ] && echo 0 || echo 1)"

printf '\n%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
