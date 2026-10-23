#!/bin/sh
# Check for note governance-guard-hardening:
#  - plugins/loom-governance/hooks/scripts/protect-governance-files.sh exists, parses
#    (bash -n, never executed) and carries each hardening mechanism by name;
#  - plugins/loom-governance/hooks/scripts/subagent-git-guard.sh exists, parses and
#    carries the deny branch for an unreadable subagent command and the update-loom
#    engine allowlist (the engine-name match, the four allowed modes, --selftest-);
#  - .claude/settings.json wires protect-governance-files.sh on PreToolUse for Bash
#    and for Write/Edit, and subagent-git-guard.sh on PreToolUse for Bash;
#  - .docs/architecture/governance-threat-model.md, where present, lists what still
#    passes;
#  - nothing sources .logic-loom/lib/parallel.sh while it is absent.
# Contract: REPO_ROOT and UPDATE_TOOLS exported, cwd = REPO_ROOT. Reads JSON only
# through json-flat.sh. Exit 0 = holds; non-zero with a last line hint= = fails.
set -u

root=${REPO_ROOT:-.}
tools=${UPDATE_TOOLS:-$root/plugins/loom-maintenance/scripts}
settings="$root/.claude/settings.json"
pgf_rel='plugins/loom-governance/hooks/scripts/protect-governance-files.sh'
sgg_rel='plugins/loom-governance/hooks/scripts/subagent-git-guard.sh'
threat="$root/.docs/architecture/governance-threat-model.md"
par_rel='.logic-loom/lib/parallel.sh'
bad=

# parses FILE : bash -n when bash is present (the hooks are bash); never executes
parses() {
  if command -v bash >/dev/null 2>&1; then bash -n "$1" >/dev/null 2>&1; else return 0; fi
}

# code FILE : the file with comment-only lines removed
code() { awk '!/^[ \t]*#/' "$1"; }

# --- 1. protect-governance-files.sh
pgf="$root/$pgf_rel"
if [ -f "$pgf" ]; then
  parses "$pgf" || bad="$bad $pgf_rel(does-not-parse)"
  pc=$(code "$pgf")
  for need in 'cp|ln|patch|rsync)' 'tar|unzip)' 'norm_path()' 'seg_names_prot()' 'CD_PREFIX' 'UNWRAP_N' 'undetermined_target'; do
    case $pc in
      *"$need"*) :;;
      *) bad="$bad $pgf_rel(lacks:$need)";;
    esac
  done
else
  bad="$bad $pgf_rel(missing)"
fi

# --- 2. subagent-git-guard.sh
sgg="$root/$sgg_rel"
if [ -f "$sgg" ]; then
  parses "$sgg" || bad="$bad $sgg_rel(does-not-parse)"
  if ! code "$sgg" | awk 'index($0, "-z \"$COMMAND\"") > 0 && index($0, "have_structured_parser") > 0 { f = 1 } END { exit (f ? 0 : 1) }'; then
    bad="$bad $sgg_rel(no-deny-on-unreadable-subagent-command)"
  fi
  # the update-loom allowlist, by name, in code (a comment does not count)
  sc=$(code "$sgg")
  for need in 'update-loom\.' '(status|detect-base|plan|help)' 'selftest-'; do
    case $sc in
      *"$need"*) :;;
      *) bad="$bad $sgg_rel(lacks-update-loom-allowlist:$need)";;
    esac
  done
else
  bad="$bad $sgg_rel(missing)"
fi

# --- 3. both still wired. wired SCRIPT TOOL : some PreToolUse group whose matcher
#        names TOOL (or is empty or *) runs SCRIPT
if [ -f "$settings" ] && flat=$(sh "$tools/json-flat.sh" "$settings" 2>/dev/null); then
  wired() {
    printf '%s\n' "$flat" | awk -F '\t' -v g="$1" -v t="$2" '
      $1 ~ "^/hooks/PreToolUse/[0-9]+/matcher$" { k = $1; sub("/matcher$", "", k); m[k] = $2 }
      $1 ~ "^/hooks/PreToolUse/[0-9]+/hooks/[0-9]+/command$" && index($2, g) > 0 {
        k = $1; sub("/hooks/[0-9]+/command$", "", k); hit[k] = 1
      }
      END {
        for (k in hit) {
          if (m[k] == "" || m[k] == "*") ok = 1
          n = split(m[k], p, "|")
          for (i = 1; i <= n; i++) if (p[i] == t) ok = 1
        }
        exit (ok ? 0 : 1)
      }'
  }
  wired "$pgf_rel" Bash  || bad="$bad .claude/settings.json(protect-governance-files.sh-not-on-Bash)"
  wired "$pgf_rel" Write || bad="$bad .claude/settings.json(protect-governance-files.sh-not-on-Write)"
  wired "$pgf_rel" Edit  || bad="$bad .claude/settings.json(protect-governance-files.sh-not-on-Edit)"
  wired "$sgg_rel" Bash  || bad="$bad .claude/settings.json(subagent-git-guard.sh-not-on-Bash)"
else
  bad="$bad .claude/settings.json(missing-or-unreadable)"
fi

# --- 4. the threat model says what still passes (docs are optional in a copy)
if [ -f "$threat" ]; then
  grep -F -q 'What still passes' "$threat" || bad="$bad .docs/architecture/governance-threat-model.md(no-what-still-passes-entry)"
fi

# --- 5. parallel.sh retired: nothing may source it once it is gone
if [ -e "$root/$par_rel" ]; then
  printf 'WARN %s is still on disk; LogicLoom no longer ships or calls it. To remove it yourself: delete the file.\n' "$par_rel"
else
  users=
  for d in .claude/hooks plugins .logic-loom/scripts .logic-loom/lib; do
    [ -d "$root/$d" ] || continue
    for f in $(find "$root/$d" -type f -name '*.sh' 2>/dev/null); do
      case $f in "$root"/plugins/loom-maintenance/updates/*) continue;; esac
      # a sourcing line: `. <path>parallel.sh` or `source <path>parallel.sh`
      if awk '!/^[ \t]*#/ && /(^|[;&|( \t])(\.|source)[ \t]+[^ \t;&|]*parallel\.sh/ { f = 1 } END { exit (f ? 0 : 1) }' "$f"; then
        users="$users ${f#"$root"/}"
      fi
    done
  done
  [ -z "$users" ] || bad="$bad $par_rel(absent-but-still-referenced-by:$users)"
fi

if [ -z "$bad" ]; then exit 0; fi
printf 'hint=The governance guards are not the hardened versions, are not wired, or something still needs the retired parallel.sh:%s; take this update and both guards close those bypasses and stay wired.\n' "$bad"
exit 1
