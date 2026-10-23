#!/bin/sh
# Check for note ci-templates-init-parity: the three CI gate templates exist and name no
# maintainer-only thing, the release-loop guide exists, initialize-project.md Step 4f offers
# the templates and writes nothing to .github/ on a decline, and the project-initialization
# skill points at Steps 4f, 4g and 4h of the command.
# Contract: REPO_ROOT exported, cwd = REPO_ROOT. Exit 0 = holds; exit 0 with a last line
# skip= = not applicable; non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
cmd="$root/plugins/loom-maintenance/commands/initialize-project.md"
skill="$root/plugins/loom-maintenance/skills/project-initialization/SKILL.md"
tdir="$root/.logic-loom/templates/workflows"
guide="$root/.docs/guides/release-loop-methodology.md"
bad=

if [ ! -f "$cmd" ] && [ ! -f "$skill" ] && [ ! -d "$tdir" ]; then
  printf 'skip=this copy has no project-initialization command, skill or workflow templates\n'
  exit 0
fi

for t in branch-topology-guard leak-guard plugin-tests; do
  f="$tdir/$t.yml.template"
  if [ ! -f "$f" ]; then
    bad="$bad .logic-loom/templates/workflows/$t.yml.template(missing)"
    continue
  fi
  # a template for YOUR repo must not carry the maintainer's branch, pointer file or names
  if grep -E 'dev-main|sdd-sync-ref|kelleysd-apps|promote-to-main' "$f" >/dev/null 2>&1; then
    bad="$bad .logic-loom/templates/workflows/$t.yml.template(names-a-maintainer-only-thing)"
  fi
done

[ -f "$guide" ] || bad="$bad .docs/guides/release-loop-methodology.md(missing)"

if [ -f "$cmd" ]; then
  grep -E '^### Step 4f' "$cmd" >/dev/null 2>&1 || bad="$bad plugins/loom-maintenance/commands/initialize-project.md(no-Step-4f)"
  grep -E '^### Step 4g' "$cmd" >/dev/null 2>&1 || bad="$bad plugins/loom-maintenance/commands/initialize-project.md(no-Step-4g)"
  grep -E '^### Step 4h' "$cmd" >/dev/null 2>&1 || bad="$bad plugins/loom-maintenance/commands/initialize-project.md(no-Step-4h)"
  grep -F '.logic-loom/templates/workflows/' "$cmd" >/dev/null 2>&1 || bad="$bad plugins/loom-maintenance/commands/initialize-project.md(does-not-offer-the-templates)"
  # the decline path writes nothing under .github/
  if ! tr '\n' ' ' < "$cmd" | tr -s ' \t' '  ' | grep -F 'write nothing to `.github/`' >/dev/null 2>&1; then
    bad="$bad plugins/loom-maintenance/commands/initialize-project.md(does-not-promise-to-leave-.github/-alone)"
  fi
fi

if [ -f "$skill" ]; then
  for s in 4f 4g 4h; do
    grep -F "Step $s" "$skill" >/dev/null 2>&1 || bad="$bad plugins/loom-maintenance/skills/project-initialization/SKILL.md(does-not-point-at-Step-$s)"
  done
fi

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=The CI gate templates or the /initialize-project steps that offer them are missing or still name maintainer-only things:%s; take this update and your copy offers the templates without touching .github/.\n' "$bad"
exit 1
