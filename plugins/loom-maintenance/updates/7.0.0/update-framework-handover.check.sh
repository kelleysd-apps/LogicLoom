#!/bin/sh
# Check for note update-framework-handover: the old updater's command opens with the
# handover and still carries the whole old procedure; the proposal extractor knows
# adopted installs; the repair steps name the installer. Template-only files are
# skipped where the copy does not have them (an adopted copy).
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Exit 0 = holds;
# non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
bad=

cmd="$root/plugins/loom-maintenance/commands/update-framework.md"
if [ ! -f "$cmd" ]; then
  bad="$bad update-framework.md(missing)"
else
  # lines before the first step or the Execution Instructions heading
  pre=$(awk '/^##+[ \t]+(Execution Instructions|Step[ \t]+[0-9])/ { exit } { print }' "$cmd")
  printf '%s\n' "$pre" | grep -q 'update-loom\.sh --status' || bad="$bad update-framework.md(no-status-line-before-step-0)"
  printf '%s\n' "$pre" | grep -q 'bundle=complete' || bad="$bad update-framework.md(no-bundle-complete-before-step-0)"
  # the old procedure is whole: the fetch, the apply and the step that advances the ref
  grep -q 'rev-parse refs/loom-upstream/main > \.sdd-sync-ref' "$cmd" || bad="$bad update-framework.md(old-procedure-missing-sync-ref-step)"
  grep -q 'extract-proposals\.sh' "$cmd" || bad="$bad update-framework.md(old-procedure-missing-extract-step)"
  grep -q -E '^##+[ \t]+Step[ \t]+[0-9]' "$cmd" || bad="$bad update-framework.md(no-steps)"
fi

ext="$root/plugins/loom-maintenance/scripts/extract-proposals.sh"
if [ ! -f "$ext" ]; then
  bad="$bad extract-proposals.sh(missing)"
else
  grep -q '^detect_adopt_mode()' "$ext" || bad="$bad extract-proposals.sh(no-detect_adopt_mode)"
  if command -v bash >/dev/null 2>&1; then
    bash -n "$ext" >/dev/null 2>&1 || bad="$bad extract-proposals.sh(does-not-parse)"
  fi
fi

[ -f "$root/plugins/loom-maintenance/skills/framework-updater/SKILL.md" ] || bad="$bad framework-updater/SKILL.md(missing)"

guide="$root/.docs/guides/FRAMEWORK_SYNC_GUIDE.md"
if [ -f "$guide" ]; then
  grep -q 'update-loom' "$guide" || bad="$bad FRAMEWORK_SYNC_GUIDE.md(no-update-loom)"
fi

# template-only: KNOWN_ISSUES.md carries the written repair and names the installer
ki="$root/KNOWN_ISSUES.md"
if [ -f "$ki" ]; then
  grep -q 'update-bootstrap' "$ki" || bad="$bad KNOWN_ISSUES.md(no-update-bootstrap)"
fi

if [ -z "$bad" ]; then
  exit 0
fi
printf 'hint=The old updater is missing its handover or part of its procedure:%s; take this update and it is restored.\n' "$bad"
exit 1
