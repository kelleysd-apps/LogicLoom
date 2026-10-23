#!/bin/sh
# Check for note claude-md-trim: CLAUDE.md no longer carries the three moved passages
# and points at their new homes; the three destination pages hold them. CLAUDE.md is a
# template-clone file, so its half skips where the copy has none (an adopted install).
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Exit 0 = holds;
# non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
bad=

# --- the destinations hold what moved (both channels)
arch="$root/.docs/architecture/loom-architecture.md"
if [ -f "$arch" ]; then
  grep -q -i 'directory structure' "$arch" || bad="$bad loom-architecture.md(no-directory-structure)"
else
  bad="$bad loom-architecture.md(missing)"
fi
pol="$root/.docs/policies/project-amendments-policy.md"
if [ -f "$pol" ]; then
  grep -q -i 'doctrine' "$pol" || bad="$bad project-amendments-policy.md(no-doctrine)"
else
  bad="$bad project-amendments-policy.md(missing)"
fi
br="$root/.brain/README.md"
if [ -f "$br" ]; then
  grep -q 'Where memory lives' "$br" || bad="$bad .brain/README.md(no-where-memory-lives)"
else
  bad="$bad .brain/README.md(missing)"
fi

# --- CLAUDE.md itself (template clones only; an adopted install has none)
cm="$root/CLAUDE.md"
if [ -f "$cm" ]; then
  [ -s "$cm" ] || bad="$bad CLAUDE.md(empty)"
  grep -q -E '^# ' "$cm" || bad="$bad CLAUDE.md(no-top-heading)"
  # the annotated tree: the moved block's own rows, matched on the wording that block used
  # (v6.6.2), so a tree-shaped line a customer wrote themselves is never flagged
  if grep -q -E '^[[:space:]]*(constitution\.md[[:space:]]+# 16 principles|amendments\.md[[:space:]]+# OPTIONAL, fork-owned|todos\.md[[:space:]]+# Level-0 SSOT, ACTIVE half|backlog\.md[[:space:]]+# Level-0 SSOT, DEFERRED half)' "$cm"; then
    bad="$bad CLAUDE.md(still-has-directory-tree)"
  fi
  grep -q 'Capture is wired' "$cm" && bad="$bad CLAUDE.md(still-has-brain-detail)"
  grep -q 'The default changed, and nothing is stranded silently' "$cm" && bad="$bad CLAUDE.md(still-has-memory-backend-text)"
  grep -q 'Adjudication defaults, all failing toward the floor' "$cm" && bad="$bad CLAUDE.md(still-has-amendments-doctrine)"
  grep -q 'loom-architecture.md' "$cm" || bad="$bad CLAUDE.md(no-pointer-to-architecture)"
  grep -q 'project-amendments-policy.md' "$cm" || bad="$bad CLAUDE.md(no-pointer-to-amendments-policy)"
  grep -q '\.brain/README.md' "$cm" || bad="$bad CLAUDE.md(no-pointer-to-brain-readme)"
fi

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=CLAUDE.md still carries reference text that moved, or the pages it moved to are missing:%s; take this update and it is restored.\n' "$bad"
exit 1
