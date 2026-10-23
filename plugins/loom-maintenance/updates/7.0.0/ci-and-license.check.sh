#!/bin/sh
# Check for note ci-and-license: in a template clone, every update-loom suite under
# tests/contract is registered in tests/run_all_tests.sh and
# .github/workflows/plugin-tests.yml, plugin-tests.yml runs no suite that no longer
# exists, neither it nor the runner names the retired migration suite, and LICENSE begins
# with the MIT text. A suite the customer added themselves and did not register is a WARN
# line, never a failure. The maintainers' release workflows (promote-to-main.yml and
# release-tag.yml) are not looked at: a clone may delete them.
# Contract: REPO_ROOT exported, cwd = REPO_ROOT. Exit 0 = holds; exit 0 with a last line
# skip= = not applicable; non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
wfdir="$root/.github/workflows"
pt="$wfdir/plugin-tests.yml"
runner="$root/tests/run_all_tests.sh"
lic="$root/LICENSE"
bad=

# An adopted copy has no .github/ and no tests/: nothing here applies to it.
if [ ! -f "$pt" ] || [ ! -d "$root/tests/contract" ]; then
  printf 'skip=this copy has no .github/workflows/plugin-tests.yml or tests/contract, so it is not a template clone\n'
  exit 0
fi

# strip FILE : the file with comments removed, so a suite named only in a comment does
# not count as registered
strip() { sed 's/[[:space:]]*#.*$//' "$1"; }

if [ ! -f "$runner" ]; then
  bad="$bad tests/run_all_tests.sh(missing)"
  run_body=
else
  run_body=$(strip "$runner")
fi
pt_body=$(strip "$pt")

# 1. every update-loom suite (test_update_*.sh) is registered in the runner and in CI.
#    test_update_framework.sh is the one documented CI exclusion (it does live network
#    I/O). Any other suite in tests/contract is either LogicLoom's older suite or one the
#    customer added; an unregistered one is reported, not failed.
suites=$(cd "$root/tests/contract" && find . -name '*.sh' -type f | sed 's|^\./||' | sort)
for s in $suites; do
  b=${s##*/}
  case $b in
    test_update_framework.sh) continue;;
    test_update_*.sh) strict=1;;
    *) strict=0;;
  esac
  case $run_body in
    *"$b"*) :;;
    *) if [ "$strict" = 1 ]; then bad="$bad $b(not-in-tests/run_all_tests.sh)"
       else printf 'WARN tests/contract/%s is not listed in tests/run_all_tests.sh; add it there if you want it run.\n' "$b"; fi;;
  esac
  case $pt_body in
    *"$b"*) :;;
    *) if [ "$strict" = 1 ]; then bad="$bad $b(not-in-plugin-tests.yml)"
       else printf 'WARN tests/contract/%s is not listed in .github/workflows/plugin-tests.yml; add a step if you want CI to run it.\n' "$b"; fi;;
  esac
done

# 2. plugin-tests.yml runs only suites that exist
for p in $(printf '%s\n' "$pt_body" | sed -n 's/^[[:space:]]*run:[[:space:]]*\(bash\|sh\)[[:space:]][[:space:]]*\([^[:space:]]*\.sh\)[[:space:]]*$/\2/p'); do
  [ -f "$root/$p" ] || bad="$bad $p(named-in-plugin-tests.yml-but-missing)"
done

# 3. the retired migration suite is named in neither the CI workflow nor the runner
for f in "$pt" "$runner"; do
  [ -f "$f" ] || continue
  if strip "$f" | grep -F 'test_release_migrations' >/dev/null 2>&1; then
    bad="$bad ${f#"$root"/}(names-test_release_migrations.sh)"
  fi
done

# 4. LICENSE begins with the MIT text
first=
[ -f "$lic" ] && first=$(sed -n '1p' "$lic")
case $first in
  "MIT License"*) :;;
  *) bad="$bad LICENSE(does-not-begin-with-MIT-License)";;
esac

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=The template CI or LICENSE is out of step with the update-loom suites:%s; take this update and the CI workflow and runner register and run the current suites and LICENSE carries the MIT text.\n' "$bad"
exit 1
