#!/bin/sh
# Check for note git-policy-tokenizer: the git_operations section of
# .claude/policies/tool-restrictions.json is present and none of the seven removed regex
# patterns is still listed in it (any other pattern there, or the same text under another
# policy, is the customer's own: a WARN line for the former, nothing for the latter), the
# two kept git-shaped rules are still there, AND the replacement is in force:
# .claude/settings.json runs git-safety-gate.sh on PreToolUse for Bash, the script
# exists, and .logic-loom/config/gate-policy.conf keeps git.push and
# git.history-rewrite at ask.
# .docs/policies/branching-strategy-policy.md no longer claims every commit prompts.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Reads JSON only
# through json-flat.sh. Exit 0 = holds; non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
tools=${UPDATE_TOOLS:-$root/plugins/loom-maintenance/scripts}
policy="$root/.claude/policies/tool-restrictions.json"
settings="$root/.claude/settings.json"
gate_rel='plugins/loom-governance/hooks/scripts/git-safety-gate.sh'
gatepol="$root/.logic-loom/config/gate-policy.conf"
branching="$root/.docs/policies/branching-strategy-policy.md"
bad=

# --- 1. tool-restrictions.json: git_operations present and none of the seven in it;
#        the two kept git-shaped rules still there
if [ -f "$policy" ]; then
  if flat=$(sh "$tools/json-flat.sh" "$policy" 2>/dev/null); then
    res=$(printf '%s\n' "$flat" | awk -F '\t' '
      BEGIN {
        n = split("git.*push.*--force|git.*checkout.*-b|git.*commit|git.*push|git.*merge|git.*rebase|git.*branch.*-D", R, "|")
        for (i = 1; i <= n; i++) removed[R[i]] = 1
      }
      $1 == "/policies/git_operations/action" { section = 1 }
      $1 ~ "^/policies/git_operations/patterns/[0-9]+/pattern$" && ($2 in removed) { old = 1 }
      $1 ~ "^/policies/dangerous_commands/patterns/[0-9]+/pattern$" && $2 == "git.*reset.*--hard.*origin/main" { keep_reset = 1 }
      $1 == "/policies/dangerous_commands/action" && $2 == "block" { dc_block = 1 }
      $1 ~ "^/policies/file_operations/patterns/[0-9]+/pattern$" && $2 == "rm.*-rf.*\\.git" { keep_gitdir = 1 }
      END {
        if (!section) print "no-git_operations-section"
        if (old) print "a-removed-regex-pattern-is-still-listed-in-git_operations"
        if (!keep_reset || !dc_block) print "the-blocked-hard-reset-to-origin/main-rule-is-gone"
        if (!keep_gitdir) print "the-.git-directory-deletion-rule-is-gone"
      }')
    for r in $res; do bad="$bad .claude/policies/tool-restrictions.json($r)"; done
    # a pattern of the customer's own in git_operations is theirs to keep: say so, do not fail
    printf '%s\n' "$flat" | awk -F '\t' '
      BEGIN {
        n = split("git.*push.*--force|git.*checkout.*-b|git.*commit|git.*push|git.*merge|git.*rebase|git.*branch.*-D", R, "|")
        for (i = 1; i <= n; i++) removed[R[i]] = 1
      }
      $1 ~ "^/policies/git_operations/patterns/[0-9]+/pattern$" && !($2 in removed) { print $2 }' |
    while IFS= read -r own; do
      printf 'WARN .claude/policies/tool-restrictions.json lists your own git_operations pattern %s; it is kept, but git approval is decided by git-safety-gate.sh and gate-policy.conf, so consider moving it there.\n' "$own"
    done
  else
    bad="$bad .claude/policies/tool-restrictions.json(does-not-parse)"
  fi
else
  bad="$bad .claude/policies/tool-restrictions.json(missing)"
fi

# --- 2. the replacement: git-safety-gate.sh wired on PreToolUse Bash, and present
if [ -f "$settings" ] && flat=$(sh "$tools/json-flat.sh" "$settings" 2>/dev/null); then
  if ! printf '%s\n' "$flat" | awk -F '\t' -v g="$gate_rel" '
    $1 ~ "^/hooks/PreToolUse/[0-9]+/matcher$" {
      k = $1; sub("/matcher$", "", k); m[k] = $2
    }
    $1 ~ "^/hooks/PreToolUse/[0-9]+/hooks/[0-9]+/command$" && index($2, g) > 0 {
      k = $1; sub("/hooks/[0-9]+/command$", "", k); hit[k] = 1
    }
    END {
      for (k in hit) {
        n = split(m[k], parts, "|")
        for (i = 1; i <= n; i++) if (parts[i] == "Bash" || parts[i] == "*") ok = 1
        if (m[k] == "") ok = 1
      }
      exit (ok ? 0 : 1)
    }'; then
    bad="$bad .claude/settings.json(git-safety-gate.sh-not-wired-on-PreToolUse-Bash)"
  fi
else
  bad="$bad .claude/settings.json(missing-or-unreadable)"
fi
[ -f "$root/$gate_rel" ] || bad="$bad $gate_rel(missing)"

# --- 3. the verdicts the gate reads: push and history rewriting stay ask
if [ -f "$gatepol" ]; then
  res=$(awk '
    { sub(/\r$/, ""); line = $0; sub(/#.*/, "", line) }
    line ~ /^[ \t]*$/ { next }
    {
      i = index(line, "="); if (i == 0) next
      key = substr(line, 1, i - 1); val = substr(line, i + 1)
      gsub(/^[ \t]+|[ \t]+$/, "", key); gsub(/^[ \t]+|[ \t]+$/, "", val)
      split(val, w, /[ \t]+/)
      if (key == "git.push" || key == "git.history-rewrite") {
        if (!(key in first)) first[key] = w[1]
        if (w[1] == "silent") loose[key] = 1
      }
    }
    END {
      if (first["git.push"] != "ask" || ("git.push" in loose)) print "git.push-is-not-ask"
      if (first["git.history-rewrite"] != "ask" || ("git.history-rewrite" in loose)) print "git.history-rewrite-is-not-ask"
    }' "$gatepol")
  for r in $res; do bad="$bad .logic-loom/config/gate-policy.conf($r)"; done
else
  bad="$bad .logic-loom/config/gate-policy.conf(missing)"
fi

# --- 4. the policy page no longer promises a prompt on every commit
if [ -f "$branching" ]; then
  if awk '{ printf "%s ", $0 }' "$branching" | grep -F -q 'every `commit`/`push`/`merge`/`rebase`/branch create or delete raises an approval prompt'; then
    bad="$bad .docs/policies/branching-strategy-policy.md(claims-every-commit-prompts)"
  fi
fi

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=Git approval is not yet owned by git-safety-gate.sh and gate-policy.conf alone, or that gate is not in force:%s; take this update and the duplicate regex list is emptied while the gate stays wired.\n' "$bad"
exit 1
