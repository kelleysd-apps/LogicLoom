#!/bin/sh
# Contract Tests: the /update-loom channel map generator (POSIX sh).
#
# .logic-loom/config/update-channels.conf is GENERATED from
# packaging/adopt/payload-manifest.txt by .logic-loom/scripts/bash/build-update-channels.sh.
# This suite proves the generator on throwaway manifests and by round-trip through the
# engine's own reader (`--selftest-map dump`, read-only): every include/exclude/rename/
# merge row arrives with the meaning the engine reads, comments and the verbs the map
# has no use for (author, defer-free) fall away, a stale committed map fails --check,
# --write repairs it, and a manifest that still carries a `defer:` is refused.
# The manifest's `#@group <name> :: <bundle-file>` directive (a comment to every other
# reader) names an installer-side payload group. The generator VALIDATES it (malformed,
# unknown, missing or empty bundle: exit 2) but emits NO rows for it: the engine sees the
# group's paths as `harness`, the group of their include rows.
set -u

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$here/../.." && pwd)
SH=${LOOM_TEST_SH:-/bin/sh}
GEN=$ROOT/.logic-loom/scripts/bash/build-update-channels.sh
ENGINE=$ROOT/plugins/loom-maintenance/scripts/update-loom.sh
MAN_REL=packaging/adopt/payload-manifest.txt
MAP_REL=.logic-loom/config/update-channels.conf
TAB=$(printf '\t')

pass=0
fail=0
t_ok() { # NAME RC
  if [ "$2" = 0 ]; then pass=$((pass + 1)); printf 'PASS  %s\n' "$1"
  else fail=$((fail + 1)); printf 'FAIL  %s\n' "$1"; fi
}
has() { printf '%s\n' "$1" | grep -E -q -- "$2"; }

if [ ! -f "$GEN" ]; then
  printf 'SKIP  no channel map generator in this tree (%s)\n' "${GEN#"$ROOT"/}"
  exit 0
fi
"$SH" -n "$GEN"
t_ok "generator parses under $SH" $?

tmp=$(mktemp -d "${TMPDIR:-/tmp}/channels-t.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT

# --- a throwaway tree with a hand-written manifest covering every verb
mk_tree() { # DIR
  mkdir -p "$1/packaging/adopt" "$1/.logic-loom/config"
  cat > "$1/$MAN_REL" <<'EOF'
# a comment, and a blank line follows

include: .logic-loom
include: plugins      # a trailing comment
include: .claude/hooks
include: .claude/commands
include: .sdd-sync-ref
include: scripts/updater :: updater
exclude: .logic-loom/tests
exclude: features/*/
exclude: .github
rename:  AGENTS.md :: .logic-loom/AGENTS.md
merge:   .claude/settings.json :: hooks-object-additive-marked
merge:   .gitignore :: append-marked-harness-block
author:  payload/rules/x.md :: .claude/rules/x.md
EOF
}

d=$tmp/a
mk_tree "$d"
OUT=$("$SH" "$GEN" --root "$d" 2>&1); RC=$?
t_ok "print: exit 0" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
has "$OUT" '^manifest-version = 1$'; t_ok "print: keeps the manifest-version header" $?
has "$OUT" '^harness = \.logic-loom :: harness$'; t_ok "print: include becomes a harness row, group harness" $?
has "$OUT" '^harness = plugins :: harness$'; t_ok "print: a trailing comment is dropped" $?
has "$OUT" '^harness = \.claude/hooks :: hooks$'; t_ok "print: .claude/hooks is group hooks" $?
has "$OUT" '^harness = scripts/updater :: updater$'; t_ok "print: an explicit :: group on an include is carried" $?
has "$OUT" '^adopt-exclude = features/\*/$'; t_ok "print: exclude becomes adopt-exclude, wildcard and trailing slash intact" $?
has "$OUT" '^rename = AGENTS\.md :: \.logic-loom/AGENTS\.md$'; t_ok "print: rename carried" $?
has "$OUT" '^merge = \.claude/settings\.json$'; t_ok "print: merge keeps only the path (strategy dropped)" $?
has "$OUT" 'payload/rules' && r=1 || r=0; t_ok "print: an author row is not a channel row" "$r"

# --- order: harness rows, then excludes, then rename, then merge; manifest order kept within each
printf '%s\n' "$OUT" | awk '/^harness =/ { h = NR } /^adopt-exclude =/ { if (!e) e = NR } /^rename =/ { r = NR } /^merge =/ { if (!m) m = NR }
  END { exit (h < e && e < r && r < m) ? 0 : 1 }'
t_ok "print: sections come harness, adopt-exclude, rename, merge" $?
[ "$(printf '%s\n' "$OUT" | grep '^harness =' | head -n 2 | tr '\n' '|')" = 'harness = .logic-loom :: harness|harness = plugins :: harness|' ]
t_ok "print: rows keep the manifest's order" $?

# --- write / check
"$SH" "$GEN" --check --root "$d" >/dev/null 2>&1
t_ok "check: a tree with no committed map is stale (exit 1)" "$([ $? = 1 ] && echo 0 || echo 1)"
"$SH" "$GEN" --write --root "$d" >/dev/null 2>&1
t_ok "write: exit 0" $?
[ -f "$d/$MAP_REL" ]; t_ok "write: creates $MAP_REL" $?
"$SH" "$GEN" --check --root "$d" >/dev/null 2>&1
t_ok "check: a freshly written map is current (exit 0)" $?
"$SH" "$GEN" --print --root "$d" | cmp -s - "$d/$MAP_REL"
t_ok "write: the file is exactly the --print output" $?
# stale: a hand edit
printf 'adopt-exclude = tests\n' >> "$d/$MAP_REL"
"$SH" "$GEN" --check --root "$d" >/dev/null 2>&1
t_ok "check: a hand-edited map is stale (exit 1)" "$([ $? = 1 ] && echo 0 || echo 1)"
"$SH" "$GEN" --write --root "$d" >/dev/null 2>&1
"$SH" "$GEN" --check --root "$d" >/dev/null 2>&1
t_ok "write: repairs a stale map" $?
# stale: the manifest moved on
printf 'exclude: tests\n' >> "$d/$MAN_REL"
"$SH" "$GEN" --check --root "$d" >/dev/null 2>&1
t_ok "check: a manifest edit makes the committed map stale (exit 1)" "$([ $? = 1 ] && echo 0 || echo 1)"
OUT=$("$SH" "$GEN" --check --root "$d" 2>&1)
has "$OUT" 'update-channels\.conf'; t_ok "check: names the file and the fix" $?

# --- the `#@group` directive: validated, adds no rows
mk_group_tree() { # DIR
  mk_tree "$1"
  mkdir -p "$1/scripts"
  h=0000000000000000000000000000000000000000000000000000000000000000
  printf '%s  %s\n%s  %s\n# a comment\n\n%s *%s\n' "$h" tools/one.sh "$h" tools/two.md "$h" tools/three.sh > "$1/scripts/bundle.sha256"
  printf '#@group updater :: scripts/bundle.sha256\n' >> "$1/$MAN_REL"
}
dg=$tmp/g
mk_group_tree "$dg"
OUT=$("$SH" "$GEN" --root "$dg" 2>&1); RC=$?
t_ok "group: a valid directive, exit 0" "$([ "$RC" = 0 ] && echo 0 || echo 1)"
d6=$tmp/h; mk_tree "$d6"
OUT6=$("$SH" "$GEN" --root "$d6" 2>&1)
[ "$OUT" = "$OUT6" ]; t_ok "group: the directive adds no rows (map identical to one without it)" $?
has "$OUT" 'tools/one\.sh' && r=1 || r=0; t_ok "group: bundle members are not emitted" "$r"
has "$OUT" '#@group' && r=1 || r=0; t_ok "group: the directive text is not copied into the map" "$r"
d7=$tmp/i; mk_group_tree "$d7"; rm -f "$d7/scripts/bundle.sha256"
"$SH" "$GEN" --print --root "$d7" >/dev/null 2>&1
t_ok "group: a missing bundle file is refused (exit 2)" "$([ $? = 2 ] && echo 0 || echo 1)"
d8=$tmp/j; mk_group_tree "$d8"; printf '#@group broken\n' >> "$d8/$MAN_REL"
"$SH" "$GEN" --print --root "$d8" >/dev/null 2>&1
t_ok "group: a malformed directive is refused (exit 2)" "$([ $? = 2 ] && echo 0 || echo 1)"
d9=$tmp/k; mk_group_tree "$d9"; printf '#@bogus x :: y\n' >> "$d9/$MAN_REL"
"$SH" "$GEN" --print --root "$d9" >/dev/null 2>&1
t_ok "group: an unknown directive is refused (exit 2)" "$([ $? = 2 ] && echo 0 || echo 1)"
d10=$tmp/l; mk_group_tree "$d10"; : > "$d10/scripts/bundle.sha256"
"$SH" "$GEN" --print --root "$d10" >/dev/null 2>&1
t_ok "group: an empty bundle listing is refused (exit 2)" "$([ $? = 2 ] && echo 0 || echo 1)"

# --- a stray defer: or an unknown verb is refused (exit 2), a missing manifest too
d2=$tmp/b
mk_tree "$d2"
printf 'defer: x :: undecided\n' >> "$d2/$MAN_REL"
"$SH" "$GEN" --print --root "$d2" >/dev/null 2>&1
t_ok "a standing defer: row is refused (exit 2)" "$([ $? = 2 ] && echo 0 || echo 1)"
d3=$tmp/c
mkdir -p "$d3"
"$SH" "$GEN" --print --root "$d3" >/dev/null 2>&1
t_ok "no manifest: exit 2" "$([ $? = 2 ] && echo 0 || echo 1)"
"$SH" "$GEN" --bogus >/dev/null 2>&1
t_ok "unknown flag: exit 2" "$([ $? = 2 ] && echo 0 || echo 1)"

# --- round trip through the engine's reader
if [ -f "$ENGINE" ]; then
  engine_dump() { # ROOTWITHMAP -> normalised rows on stdout
    ed=$1
    git -C "$ed" init -q 2>/dev/null
    git -C "$ed" add -A >/dev/null 2>&1
    git -C "$ed" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m map >/dev/null 2>&1
    ( cd "$ed" && "$SH" "$ENGINE" --selftest-map dump 2>/dev/null )
  }
  d4=$tmp/e
  mk_tree "$d4"
  "$SH" "$GEN" --write --root "$d4" >/dev/null 2>&1
  DUMP=$(engine_dump "$d4")
  has "$DUMP" "^version${TAB}1\$"; t_ok "engine: reads manifest-version 1" $?
  [ "$(printf '%s\n' "$DUMP" | awk -F'\t' '$1=="harness" { print $2 "=" $3 }' | tr '\n' ' ')" = '.logic-loom=harness plugins=harness .claude/hooks=hooks .claude/commands=harness .sdd-sync-ref=harness scripts/updater=updater ' ]
  t_ok "engine: harness rows carry their groups" $?
  [ "$(printf '%s\n' "$DUMP" | awk -F'\t' '$1=="exclude" { print $2 }' | tr '\n' ' ')" = '.logic-loom/tests features/*/ .github ' ]
  t_ok "engine: exclude rows (wildcards intact)" $?
  has "$DUMP" "^rename${TAB}AGENTS\\.md${TAB}\\.logic-loom/AGENTS\\.md\$"; t_ok "engine: the rename row" $?
  [ "$(printf '%s\n' "$DUMP" | awk -F'\t' '$1=="merge" { print $2 }' | tr '\n' ' ')" = '.claude/settings.json .gitignore ' ]
  t_ok "engine: the merge rows" $?

  # the real manifest: the engine must read exactly its include/exclude/rename/merge rows
  if [ -f "$ROOT/$MAN_REL" ]; then
    d5=$tmp/f
    mkdir -p "$d5/packaging/adopt"
    cp "$ROOT/$MAN_REL" "$d5/$MAN_REL"
    GBUN=$(sed -n 's/^#@group[ \t]*[A-Za-z0-9_-]*[ \t]*::[ \t]*//p' "$ROOT/$MAN_REL" | head -n 1)
    if [ -n "$GBUN" ]; then mkdir -p "$d5/$(dirname "$GBUN")"; cp "$ROOT/$GBUN" "$d5/$GBUN"; fi
    "$SH" "$GEN" --write --root "$d5" >/dev/null 2>&1
    t_ok "real manifest: the generator accepts it" $?
    DUMP=$(engine_dump "$d5")
    INC=$(awk '/^include:/ { sub(/^include:[ \t]*/,""); sub(/[ \t]*#.*/,""); sub(/[ \t]*::.*/,""); print }' "$ROOT/$MAN_REL" | sort)
    EXC=$(awk '/^exclude:/ { sub(/^exclude:[ \t]*/,""); sub(/[ \t]*#.*/,""); print }' "$ROOT/$MAN_REL" | sort)
    REN=$(awk '/^rename:/ { sub(/^rename:[ \t]*/,""); sub(/[ \t]*#.*/,""); print }' "$ROOT/$MAN_REL" | sort)
    MRG=$(awk '/^merge:/ { sub(/^merge:[ \t]*/,""); sub(/[ \t]*#.*/,""); sub(/[ \t]*::.*/,""); print }' "$ROOT/$MAN_REL" | sort)
    [ "$(printf '%s\n' "$DUMP" | awk -F'\t' '$1=="harness" { print $2 }' | sort)" = "$INC" ]
    t_ok "real manifest: harness rows are exactly its include rows" $?
    [ "$(printf '%s\n' "$DUMP" | awk -F'\t' '$1=="exclude" { print $2 }' | sort)" = "$EXC" ]
    t_ok "real manifest: adopt-exclude rows are exactly its exclude rows" $?
    [ "$(printf '%s\n' "$DUMP" | awk -F'\t' '$1=="rename" { print $2 " :: " $3 }' | sort)" = "$REN" ]
    t_ok "real manifest: the rename rows match" $?
    [ "$(printf '%s\n' "$DUMP" | awk -F'\t' '$1=="merge" { print $2 }' | sort)" = "$MRG" ]
    t_ok "real manifest: the merge rows match" $?
    has "$DUMP" "^harness${TAB}\\.claude/hooks${TAB}hooks\$"; t_ok "real manifest: .claude/hooks stays group hooks" $?
  fi
else
  printf 'SKIP  no update engine in this tree; the round-trip cases are not run\n'
fi

printf '\n%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
