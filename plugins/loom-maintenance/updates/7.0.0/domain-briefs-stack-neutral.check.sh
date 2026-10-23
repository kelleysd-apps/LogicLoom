#!/bin/sh
# Check for note domain-briefs-stack-neutral: none of the seven shipped briefs under
# plugins/loom-governance/domain-briefs names a React/Next stack or its file layout,
# get_domain_brief in .logic-loom/scripts/bash/common.sh appends the project overlay after
# the shipped brief, and .logic-loom/domain-briefs/README.md exists.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Exit 0 = holds.
set -u

root=${REPO_ROOT:-.}
bad=

for d in backend database devops frontend performance security testing; do
  f="$root/plugins/loom-governance/domain-briefs/$d.md"
  [ -f "$f" ] || continue
  if grep -q -E 'src/components/\*\*|src/pages/\*\*|src/app/\*\*|\*\.tsx|React|Next\.js' "$f"; then
    bad="$bad plugins/loom-governance/domain-briefs/$d.md(react-next-stack)"
  fi
done

cs="$root/.logic-loom/scripts/bash/common.sh"
if [ -f "$cs" ]; then
  # the overlay path must be read, and only after the shipped brief path is read
  if ! awk '
      index($0, "plugins/$gov_dir/domain-briefs/") { shipped = NR }
      index($0, ".logic-loom/domain-briefs/${domain}.md") { overlay = NR }
      END { exit ((shipped > 0 && overlay > shipped) ? 0 : 1) }
    ' "$cs"; then
    bad="$bad .logic-loom/scripts/bash/common.sh(no-overlay-after-brief)"
  fi
fi

if [ ! -f "$root/.logic-loom/domain-briefs/README.md" ]; then
  bad="$bad .logic-loom/domain-briefs/README.md(missing)"
fi

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=The domain briefs still assume a React/Next stack or the project overlay is not wired in:%s; take this update and your own stack goes in .logic-loom/domain-briefs.\n' "$bad"
exit 1
