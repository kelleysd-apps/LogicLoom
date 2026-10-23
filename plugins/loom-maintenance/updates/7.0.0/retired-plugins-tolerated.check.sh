#!/bin/sh
# Check for note retired-plugins-tolerated: validate-plugin-manifests.py reads
# retired-plugins.txt, and no file the note touches names release-migrations.conf
# or release-migrations.sh. Contract: REPO_ROOT exported, cwd = REPO_ROOT.
# Exit 0 = holds (or skip=); non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
val=".logic-loom/scripts/python/validate-plugin-manifests.py"
files=".logic-loom/scripts/python/validate-plugin-manifests.py .claude/context/skills.md tests/contract/test_bash32_floor.sh tests/contract/test_model_agnostic.sh tests/contract/test_adopt_applier.sh tests/contract/test_plugin_manifest_schema.sh tests/contract/test_deprecation.sh tests/contract/plugins/test_plugin_lifecycle.sh"

if [ ! -f "$root/$val" ]; then
  printf 'skip=the manifest validator is not in this copy\n'
  exit 0
fi

if ! grep -F 'retired-plugins.txt' "$root/$val" >/dev/null 2>&1; then
  printf 'hint=Your manifest validator does not read the list of retired plugins; take this update and it does.\n'
  exit 1
fi

for f in $files; do
  [ -f "$root/$f" ] || continue
  if grep -E 'release-migrations\.(conf|sh)' "$root/$f" >/dev/null 2>&1; then
    printf 'hint=%s still points at the retired migration table; take this update and it reads retired-plugins.txt instead.\n' "$f"
    exit 1
  fi
done
exit 0
