#!/bin/sh
# Check for note update-loom-test-suite: the updater's suites exist, are registered with
# the other contract tests, and every case file under tests/update-loom is one the suite
# actually runs. Not applicable where there is no tests/ folder (an adopted copy).
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Exit 0 = holds;
# skip= with exit 0 = not applicable; non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}

if [ ! -d "$root/tests" ]; then
  printf 'skip=no tests folder in this copy\n'
  exit 0
fi

bad=
reg="$root/tests/run_all_tests.sh"
for t in test_update_loom test_update_notes test_update_bundle; do
  f="tests/contract/$t.sh"
  if [ ! -f "$root/$f" ]; then bad="$bad $f(missing)"; continue; fi
  if [ -f "$reg" ]; then
    grep -q "$f" "$reg" || bad="$bad $f(not-in-run_all_tests.sh)"
  else
    bad="$bad tests/run_all_tests.sh(missing)"
  fi
done

# the release-shape suite carries the release-leak assertions this release added
gates="$root/tests/contract/test_shipped_gates_vs_strip.sh"
if [ -f "$gates" ]; then
  grep -q 'release tree: project.conf has no uncommented repo' "$gates" \
    || bad="$bad tests/contract/test_shipped_gates_vs_strip.sh(no-release-leak-assertions)"
else
  bad="$bad tests/contract/test_shipped_gates_vs_strip.sh(missing)"
fi

for lib in tests/update-loom/lib.sh tests/update-loom/notes-lib.sh; do
  [ -f "$root/$lib" ] || bad="$bad $lib(missing)"
done

# the engine suite must run every case file: by a glob over cases-*.sh, or by naming each
runner="$root/tests/contract/test_update_loom.sh"
if [ -f "$runner" ]; then
  if ! grep -q 'cases-\*\.sh' "$runner"; then
    for c in "$root"/tests/update-loom/cases-*.sh; do
      [ -f "$c" ] || continue
      b=${c##*/}
      grep -q "$b" "$runner" || bad="$bad tests/update-loom/$b(never-run)"
    done
  fi
  n=0
  for c in "$root"/tests/update-loom/cases-*.sh; do [ -f "$c" ] && n=$((n + 1)); done
  [ "$n" -gt 0 ] || bad="$bad tests/update-loom(no-case-files)"
fi

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=The updater test suite is incomplete or does not run all its cases:%s; take this update and it is restored.\n' "$bad"
exit 1
