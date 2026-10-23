#!/bin/sh
# Contract Tests: every improvement note's check is proven both ways (POSIX sh).
#
# For each note under plugins/loom-maintenance/updates/<release>/<id>.md that names a
# check, this suite runs the check (per the check contract: REPO_ROOT and UPDATE_TOOLS
# exported, cwd = REPO_ROOT, checks called directly so the result is strict in every
# tree) against
#   (i)   the template tree (this repo's root),
#   (ii)  a sanitized-template tree (a copy of the working tree run through
#         sanitize-for-template, strip-harness-dev and history-scrub),
#   (iii) an adopted-payload tree (the sanitized tree filtered by the include/exclude/
#         rename rows of packaging/adopt/payload-manifest.txt; merge targets copied whole)
# and each must exit 0 (a last line skip=<reason> counts), then against a planted
# defect, which must exit non-zero with a last line hint=<sentence>. A check that exits
# 0 on its planted defect "cannot fail" and fails the suite. A check with no defect
# fixture directory fails the suite. The linter must report problems=0 over the notes.
#
# Defect-fixture convention: tests/fixtures/update-notes/<note-id>/tree/ is overlaid
# onto a copy of the template tree, so the fixture holds ONLY the defect files (a file
# there replaces the same path in the copy). An optional <note-id>/delete lists, one
# repo-relative path per line, files to remove from the copy first. Overlays are undone
# after each check.
#
# Environment (all optional)
#   UPDATE_NOTES_DIR       notes folder     (default plugins/loom-maintenance/updates)
#   UPDATE_NOTES_FIXTURES  defect fixtures  (default tests/fixtures/update-notes)
#   LOOM_TEST_SH           interpreter for the checks and linter (default /bin/sh)
# With no notes the default run prints `notes=none` and passes: a tree older than the
# notes must never fail. The SELF-TEST section always runs the same machinery over
# Phase 0's fixture notes (tests/update-loom/fixtures/notes/) with defects under
# tests/update-loom/fixtures/notes-defects/<id>/, whose _good/tree/ overlay is applied
# to all three trees (those notes describe a fixture world, not this repo), proves the
# green path, and proves two red paths on temp copies: a check with no fixture dir and a
# check that passes on its planted defect.
set -u

here=$(CDPATH= cd -- "$(dirname -- "$0")/../update-loom" && pwd)
. "$here/lib.sh"
. "$here/notes-lib.sh"

cd "$UL_T_ROOT" || exit 1
printf 'Interpreter: %s\n' "$SH"

total_pass=0
total_fail=0
t_ok() { # NAME RC : PASS/FAIL line, counted
  if [ "$2" = 0 ]; then total_pass=$((total_pass + 1)); printf 'PASS  %s\n' "$1"
  else total_fail=$((total_fail + 1)); printf 'FAIL  %s\n' "$1"; fi
}
have() { grep -q -- "$2" "$1"; }

out=$(ul_t_tmp)/out.txt

# ------------------------------------------------------------------ real notes
notes=${UPDATE_NOTES_DIR:-plugins/loom-maintenance/updates}
fixtures=${UPDATE_NOTES_FIXTURES:-tests/fixtures/update-notes}
case $notes in /*) ;; *) notes=$UL_T_ROOT/$notes;; esac
case $fixtures in /*) ;; *) fixtures=$UL_T_ROOT/$fixtures;; esac

echo "== notes: $notes"
if [ -n "${UPDATE_NOTES_DIR:-}" ] && [ ! -d "$notes" ]; then
  t_ok "UPDATE_NOTES_DIR is set but does not exist: $notes" 1
fi
un_run "$notes" "$fixtures" "" "" > "$out"
rc=$?
if have "$out" '^notes=none$'; then
  echo "notes=none"
  t_ok "no notes yet: nothing to prove, the suite passes" 0
else
  grep -v '^runner ' "$out" | sed -e 's/^ok /PASS  /' -e 's/^BAD /FAIL  /'
  rp=$(sed -n 's/^runner pass=\([0-9]*\) .*/\1/p' "$out"); rf=$(sed -n 's/^runner .*fail=\([0-9]*\)$/\1/p' "$out")
  total_pass=$((total_pass + ${rp:-0})); total_fail=$((total_fail + ${rf:-0}))
  t_ok "real notes: every check proven in all three trees and on its defect" "$rc"
fi

# ------------------------------------------------------------------- self-test
echo "== self-test: Phase 0 fixture notes"
st_notes=$UL_T_FIX/notes
st_fx=$UL_T_FIX/notes-defects
st_good=$st_fx/_good/tree
st_flags="--no-tree-rules"

un_run "$st_notes" "$st_fx" "$st_good" "$st_flags" > "$out"
rc=$?
t_ok "self-test green: the fixture notes pass lint and all three trees and their defects" "$rc"
t_ok "self-test green: every fixture note's check ran in all three trees" "$(c=$(grep -c ' tree: ' "$out"); [ "$c" -ge 15 ]; echo $?)"
t_ok "self-test green: planted defects fail with a hint" "$(c=$(grep -c 'defect fixture fails with a hint' "$out"); [ "$c" -ge 5 ]; echo $?)"
[ "$rc" = 0 ] || sed 's/^/    /' "$out"

# red 1: a check with no defect fixture directory
echo "== self-test: red path, no defect fixture"
r1=$(ul_t_tmp)
mkdir -p "$r1/notes" "$r1/fx"
cp -R "$st_notes/." "$r1/notes/"
cp -R "$st_fx/." "$r1/fx/"
sed 's/^id: fixture-doc-guidance$/id: fixture-doc-orphan/; s/^check: .*/check: fixture-doc-orphan.check.sh/' \
  "$st_notes/7.0.0/fixture-doc-guidance.md" > "$r1/notes/7.0.0/fixture-doc-orphan.md"
cp "$st_notes/7.0.0/fixture-doc-guidance.check.sh" "$r1/notes/7.0.0/fixture-doc-orphan.check.sh"
un_run "$r1/notes" "$r1/fx" "$st_good" "$st_flags" > "$out"
rc=$?
t_ok "no defect fixture: the runner reports the suite as failed" "$([ "$rc" != 0 ]; echo $?)"
t_ok "no defect fixture: the missing directory is named on a BAD line" "$(grep -q '^BAD fixture-doc-orphan no defect fixture directory' "$out"; echo $?)"
t_ok "no defect fixture: only that note is blamed" "$(c=$(grep -c '^BAD ' "$out"); [ "$c" = 1 ]; echo $?)"

# red 2: a check that wrongly passes on its planted defect
echo "== self-test: red path, check cannot fail"
r2=$(ul_t_tmp)
mkdir -p "$r2/notes/7.0.0" "$r2/fx/fixture-doc-guidance"
cp "$st_notes/7.0.0/fixture-doc-guidance.md" "$r2/notes/7.0.0/"
cat > "$r2/notes/7.0.0/fixture-doc-guidance.check.sh" <<'CHK'
#!/bin/sh
# Wrong on purpose: always passes. Mentions .docs/guides/FIXTURE.md so lint is not the failure.
exit 0
CHK
cp -R "$st_fx/fixture-doc-guidance/." "$r2/fx/fixture-doc-guidance/"
un_run "$r2/notes" "$r2/fx" "$st_good" "$st_flags" > "$out"
rc=$?
t_ok "check cannot fail: the runner reports the suite as failed" "$([ "$rc" != 0 ]; echo $?)"
t_ok "check cannot fail: reported as 'check cannot fail' for that note" "$(grep -q '^BAD fixture-doc-guidance check cannot fail' "$out"; echo $?)"

# red 3: a check that skips in all three trees proves nothing
echo "== self-test: red path, check skips everywhere"
r3=$(ul_t_tmp)
mkdir -p "$r3/notes/7.0.0" "$r3/fx/fixture-doc-guidance"
cp "$st_notes/7.0.0/fixture-doc-guidance.md" "$r3/notes/7.0.0/"
cat > "$r3/notes/7.0.0/fixture-doc-guidance.check.sh" <<'CHK'
#!/bin/sh
echo "skip=not applicable here"
exit 0
CHK
cp -R "$st_fx/fixture-doc-guidance/." "$r3/fx/fixture-doc-guidance/"
un_run "$r3/notes" "$r3/fx" "$st_good" "$st_flags" > "$out"
rc=$?
t_ok "all-skip: the runner reports the suite as failed" "$([ "$rc" != 0 ]; echo $?)"
t_ok "all-skip: named as skipped in all three trees" "$(grep -q '^BAD fixture-doc-guidance check skipped in all three trees' "$out"; echo $?)"

# red/green 4: the defect fixture may name its base tree
echo "== self-test: defect base tree"
r4=$(ul_t_tmp)
mkdir -p "$r4/notes/7.0.0" "$r4/fx/fixture-doc-guidance"
cp "$st_notes/7.0.0/fixture-doc-guidance.md" "$r4/notes/7.0.0/"
cat > "$r4/notes/7.0.0/fixture-doc-guidance.check.sh" <<'CHK'
#!/bin/sh
# Fails only when the tree carries a marker file that only the defect plants.
if [ -f "$REPO_ROOT/.base-marker-planted" ]; then echo "hint=planted marker present"; exit 1; fi
echo "holds"
exit 0
CHK
mkdir -p "$r4/fx/fixture-doc-guidance/tree"
: > "$r4/fx/fixture-doc-guidance/tree/.base-marker-planted"
printf 'adopted\n' > "$r4/fx/fixture-doc-guidance/base"
un_run "$r4/notes" "$r4/fx" "$st_good" "$st_flags" > "$out"
rc=$?
t_ok "base tree: a defect planted on the adopted tree fails with a hint" "$(grep -q '^ok fixture-doc-guidance defect fixture fails with a hint' "$out"; echo $?)"
printf 'nonsense\n' > "$r4/fx/fixture-doc-guidance/base"
un_run "$r4/notes" "$r4/fx" "$st_good" "$st_flags" > "$out"
t_ok "base tree: an unknown base name is a BAD line" "$(grep -q '^BAD fixture-doc-guidance defect fixture failed' "$out"; echo $?)"

printf 'Results: %s passed, %s failed\n' "$total_pass" "$total_fail"
[ "$total_fail" = 0 ]
