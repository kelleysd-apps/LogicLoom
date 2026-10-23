#!/bin/sh
# Check for note skill-commands-resolve: the cross-check skill's codex example carries a
# model flag wired to CROSS_CHECK_OPENAI_MODEL, and the project-graph skill, the /graph
# command and the convention doc name @optave/codegraph and never the unpublished package.
# Contract: REPO_ROOT exported, cwd = REPO_ROOT. Exit 0 = holds; exit 0 with a last line
# skip= = not applicable; non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
cc="$root/plugins/loom-orchestrator/skills/cross-check/SKILL.md"
pg="$root/plugins/loom-orchestrator/skills/project-graph/SKILL.md"
gc="$root/plugins/loom-orchestrator/commands/graph.md"
cv="$root/.docs/architecture/project-graph-convention.md"
bad=
seen=0

if [ -f "$cc" ]; then
  seen=$((seen + 1))
  # every fenced bash block that runs codex read-only must pass -m and read the override
  r=$(awk '
    /^```bash/ { inblock = 1; buf = ""; next }
    /^```/ {
      if (inblock && buf ~ /codex exec --sandbox read-only/) {
        found = 1
        if (buf !~ /(-m |--model)/) nomodel = 1
        if (buf !~ /CROSS_CHECK_OPENAI_MODEL/) noenv = 1
      }
      inblock = 0; buf = ""; next
    }
    inblock && !/^[[:space:]]*#/ { buf = buf $0 "\n" }
    END { print (found ? "found" : "none") (nomodel ? " nomodel" : "") (noenv ? " noenv" : "") }
  ' "$cc")
  case $r in
    none*) bad="$bad plugins/loom-orchestrator/skills/cross-check/SKILL.md(no-codex-example)";;
  esac
  case $r in
    *nomodel*) bad="$bad plugins/loom-orchestrator/skills/cross-check/SKILL.md(codex-has-no-model-flag)";;
  esac
  case $r in
    *noenv*) bad="$bad plugins/loom-orchestrator/skills/cross-check/SKILL.md(model-ignores-CROSS_CHECK_OPENAI_MODEL)";;
  esac
  # the fallback written in the command must equal the default models.conf documents
  models="$root/.logic-loom/config/models.conf"
  if [ -f "$models" ]; then
    want=$(sed -n 's/^#[[:space:]]*OpenAI[[:space:]]*->[[:space:]]*\([^[:space:]]*\).*/\1/p' "$models" | sed -n '1p')
    have=$(sed -n 's/.*\${CROSS_CHECK_OPENAI_MODEL:-\([^}]*\)}.*/\1/p' "$cc" | sed -n '1p')
    if [ -n "$want" ] && [ -n "$have" ] && [ "$want" != "$have" ]; then
      bad="$bad plugins/loom-orchestrator/skills/cross-check/SKILL.md(fallback-model-differs-from-models.conf)"
    fi
  fi
fi

for f in "$pg" "$gc" "$cv"; do
  [ -f "$f" ] || continue
  seen=$((seen + 1))
  rel=${f#"$root"/}
  if grep -F 'ops-codegraph-tool' "$f" >/dev/null 2>&1; then
    bad="$bad $rel(names-the-unpublished-package)"
  fi
  if ! grep -F '@optave/codegraph' "$f" >/dev/null 2>&1; then
    bad="$bad $rel(does-not-name-@optave/codegraph)"
  fi
done

if [ "$seen" -eq 0 ]; then
  printf 'skip=this copy has none of the cross-check and graph documents\n'
  exit 0
fi
if [ -z "$bad" ]; then exit 0; fi
printf 'hint=A cross-check or graph document still runs codex without the documented model or names an npm package that does not exist:%s; take this update and each names things that resolve.\n' "$bad"
exit 1
