#!/bin/sh
# Check for note constitution-honest-scope: .logic-loom/memory/constitution.md Principle XIV
# carries the harness-scope sentence and no longer claims subagents are denied all git or
# that every git command needs approval; .docs/architecture/model-selection-policy.md credits
# the provider boundary to Principle XIV.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Exit 0 = holds.
set -u

root=${REPO_ROOT:-.}
bad=
old_a='denies ALL git'
old_b='ALL git commands require explicit user approval'

# flat FILE : the file on one line with runs of whitespace collapsed, so a sentence
# wrapped across lines still matches
flat() { awk '{ printf "%s ", $0 }' "$1" | tr -s ' \t' '  '; }

con="$root/.logic-loom/memory/constitution.md"
pol="$root/.docs/architecture/model-selection-policy.md"

if [ ! -f "$con" ] && [ ! -f "$pol" ]; then
  printf 'skip=this copy has neither the constitution nor the model-selection policy\n'
  exit 0
fi

if [ -f "$con" ]; then
  c=$(flat "$con")
  case $c in
    *"the harness's own orchestration"*) :;;
    *) bad="$bad .logic-loom/memory/constitution.md(no-harness-scope-sentence)";;
  esac
  case $c in
    *"$old_a"*) bad="$bad .logic-loom/memory/constitution.md(claims-subagents-denied-all-git)";;
  esac
  case $c in
    *"$old_b"*) bad="$bad .logic-loom/memory/constitution.md(claims-every-git-command-prompts)";;
  esac
fi

if [ -f "$pol" ]; then
  p=$(flat "$pol")
  case $p in
    *"Principle VI (provider boundary)"*|*"Principle VI advisory + read-only boundary"*)
      bad="$bad .docs/architecture/model-selection-policy.md(credits-boundary-to-Principle-VI)";;
  esac
fi

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=The constitution or the model-selection policy still overstates the guards or credits the provider boundary to the wrong principle:%s; take this update and they say what is true.\n' "$bad"
exit 1
