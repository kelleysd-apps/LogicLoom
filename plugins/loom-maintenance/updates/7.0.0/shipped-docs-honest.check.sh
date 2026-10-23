#!/bin/sh
# Check for note shipped-docs-honest: the touched docs cite no document the adopt
# payload excludes, install.sh and check-gh-telemetry.sh print no pointer to a file an
# adopter lacks, architecture.conf sets no TOTAL_AGENT_COUNT, CONTRIBUTING.md points
# at the improvement notes, and the three scaffolds a project copies no longer say
# /update-framework will not touch them.
# Contract: REPO_ROOT exported, cwd = REPO_ROOT. Exit 0 = holds; exit 0 with a last
# line skip= = not applicable; non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
bad=
seen=0

# The touched documents (the same set as the note's touches rows).
docs='.docs/agents/shared/task-handoffs/README.md
.docs/agents/shared/task-handoffs/context-transfers.md
.docs/architecture/freeze-scope-protocol.md
.docs/architecture/evaluator-protocol.md
.docs/policies/code-review-policy.md
.docs/policies/environment-promotion-policy.md
.docs/policies/shell-idiom-policy.md
.docs/policies/todo-architecture-policy.md
.logic-loom/adapters/HOSTS.md
.logic-loom/adapters/README.md
.logic-loom/memory/constitution_update_checklist.md
features/README.md
plugins/CONTRIBUTING.md
plugins/MANIFEST-SCHEMA.md
plugins/TESTING.md
plugins/loom-creation/skills/create-plugin/SKILL.md
plugins/loom-governance/skills/governance-preflight/SKILL.md'

# 1. no citation of a .md document under a docs prefix the payload excludes, and no
#    pointer to START_HERE.md or the retired migration guide. Directory and data-file
#    paths (write targets such as .docs/governance/audit/) are not citations.
for f in $docs; do
  [ -f "$root/$f" ] || continue
  seen=$((seen + 1))
  hits=$(awk '
    {
      line = $0
      while (match(line, /(\.docs\/(governance|design|reports|memory|archive|history|reviews)\/[A-Za-z0-9_.\/-]*\.md|START_HERE\.md|\.docs\/guides\/MIGRATION_GUIDE\.md)/)) {
        print FNR ": " substr(line, RSTART, RLENGTH)
        line = substr(line, RSTART + RLENGTH)
      }
    }
  ' "$root/$f")
  if [ -n "$hits" ]; then
    bad="$bad $f"
    printf '%s cites a document this copy does not carry:\n%s\n' "$f" "$hits"
  fi
done

# 2. install.sh: no instruction to verify enforcement with a tests/contract file, and it
#    does name the checks an adopter can run.
ins="$root/.logic-loom/adapters/install.sh"
if [ -f "$ins" ]; then
  seen=$((seen + 1))
  if grep -E '^[[:space:]]*Verify enforcement:.*tests/contract/' "$ins" >/dev/null 2>&1; then
    bad="$bad .logic-loom/adapters/install.sh(verify-line-names-tests/contract)"
  fi
  if ! grep -F 'core.hooksPath' "$ins" >/dev/null 2>&1; then
    bad="$bad .logic-loom/adapters/install.sh(no-core.hooksPath-check)"
  fi
fi

# 3. check-gh-telemetry.sh: no printed pointer to START_HERE.md (a comment may cite it).
gh="$root/.logic-loom/scripts/bash/check-gh-telemetry.sh"
if [ -f "$gh" ]; then
  seen=$((seen + 1))
  if awk '/^[[:space:]]*#/ { next } index($0, "START_HERE.md") { f = 1 } END { exit (f ? 0 : 1) }' "$gh"; then
    bad="$bad .logic-loom/scripts/bash/check-gh-telemetry.sh(prints-START_HERE.md)"
  fi
fi

# 4. architecture.conf: the drifted count key is not set (a comment may name it).
arch="$root/.logic-loom/config/architecture.conf"
if [ -f "$arch" ]; then
  seen=$((seen + 1))
  if grep -E '^[[:space:]]*TOTAL_AGENT_COUNT[[:space:]]*=' "$arch" >/dev/null 2>&1; then
    bad="$bad .logic-loom/config/architecture.conf(sets-TOTAL_AGENT_COUNT)"
  fi
fi

# 5. CONTRIBUTING.md describes shipping a change as an improvement note.
con="$root/plugins/CONTRIBUTING.md"
if [ -f "$con" ] && ! grep -F 'loom-maintenance/updates/' "$con" >/dev/null 2>&1; then
  bad="$bad plugins/CONTRIBUTING.md(no-pointer-to-loom-maintenance/updates/)"
fi

# 6. the three scaffolds a project copies and owns no longer say /update-framework will
#    not touch (or has nothing to propose against) them.
for t in .logic-loom/templates/amendments-template.md \
         .logic-loom/templates/environment-promotion/check-branch-base.sh.tmpl \
         .logic-loom/templates/environment-promotion/deploy-seam.sh.tmpl; do
  [ -f "$root/$t" ] || continue
  seen=$((seen + 1))
  if grep -E '/update-framework' "$root/$t" | grep -E 'will not touch|nothing to propose' >/dev/null 2>&1; then
    bad="$bad $t(still-says-update-framework-will-not-touch-it)"
  fi
done

if [ "$seen" -eq 0 ]; then
  printf 'skip=none of the files this note covers exist in this copy\n'
  exit 0
fi
if [ -z "$bad" ]; then exit 0; fi
printf 'hint=A shipped document or script still points at something your copy does not have or states a drifted count:%s; take this update and each says only what is true here.\n' "$bad"
exit 1
