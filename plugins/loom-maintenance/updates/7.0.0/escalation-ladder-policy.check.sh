#!/bin/sh
# Check for note escalation-ladder-policy: the policy page states the four rungs and the
# +3 rule, the checker is Haiku with no write tool, advisor and reviewer cannot write,
# and .logic-loom/config/models.conf names the three roles.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Exit 0 = holds.
set -u

root=${REPO_ROOT:-.}
bad=

pol="$root/.docs/policies/escalation-policy.md"
if [ ! -f "$pol" ]; then
  bad="$bad .docs/policies/escalation-policy.md(missing)"
else
  for r in Light Standard Heavy Max; do
    grep -q "\*\*$r\*\*" "$pol" || bad="$bad escalation-policy.md(rung-$r)"
  done
  # the auth/payment/customer-data case is a +3 on top, never a bare 3
  awk '
    /^\|[ \t]*\+3[ \t]*\|/ && /auth/ && /payment/ && /customer-data/ { ok = 1 }
    END { exit (ok ? 0 : 1) }
  ' "$pol" || bad="$bad escalation-policy.md(+3-line)"
fi

# tools: prints the tool names listed in an agent file's frontmatter; model: prints the model
agent_tools() {
  awk '
    NR == 1 { if ($0 != "---") exit; next }
    $0 == "---" { exit }
    /^tools:/ { t = 1; next }
    t && /^[ \t]+-[ \t]/ { v = $0; sub(/^[ \t]+-[ \t]*/, "", v); print v; next }
    t { t = 0 }
  ' "$1"
}
agent_model() {
  awk '
    NR == 1 { if ($0 != "---") exit; next }
    $0 == "---" { exit }
    /^model:/ { v = $0; sub(/^model:[ \t]*/, "", v); print v; exit }
  ' "$1"
}

for n in checker advisor reviewer; do
  f="$root/.claude/agents/$n.md"
  if [ ! -f "$f" ]; then bad="$bad .claude/agents/$n.md(missing)"; continue; fi
  if agent_tools "$f" | grep -q -E '^(Write|Edit|MultiEdit|NotebookEdit)$'; then
    bad="$bad .claude/agents/$n.md(can-write)"
  fi
done
cm=$(agent_model "$root/.claude/agents/checker.md" 2>/dev/null)
if [ -f "$root/.claude/agents/checker.md" ] && [ "$cm" != haiku ]; then
  bad="$bad .claude/agents/checker.md(model-not-haiku)"
fi

mc="$root/.logic-loom/config/models.conf"
if [ -f "$mc" ]; then
  for k in LOOM_MODEL_CHECKER LOOM_MODEL_ADVISOR LOOM_MODEL_REVIEWER; do
    grep -q "^$k[[:space:]]*=" "$mc" || bad="$bad .logic-loom/config/models.conf($k)"
  done
fi

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=The escalation ladder is incomplete or lets a check-and-report worker write:%s; take this update and it is restored.\n' "$bad"
exit 1
