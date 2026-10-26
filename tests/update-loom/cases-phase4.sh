#!/bin/sh
# Cases for the Phase 4 maintainer decisions (2026-10-25):
#   1. --detect-base keeps the three best "closest" candidates (candidate=<sha> <n>
#      lines, best first) and leaves its first line exactly as it was.
#   2. --plan prints snoozed=<n> (always) and snoozed_ids=<id,id> (when n > 0); a
#      declined note whose text is unchanged is snoozed, --revisit offers it again,
#      and a declined-final note is never counted.
#   3. The skill and the command say what the engine now gives them: the candidate
#      question, the one-line revisit reminder, `/update-loom revisit`, and the
#      declined list in the final report.
# POSIX sh. Prints PASS/FAIL lines; exit status is the overall result.
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$here/lib.sh"

ENG_SRC=$UL_T_ENGDIR/update-loom.sh
COMMON=$UL_T_ENGDIR/update-loom-common.sh
SKILL=$UL_T_ROOT/plugins/loom-maintenance/skills/update-loom/SKILL.md
CMD=$UL_T_ROOT/plugins/loom-maintenance/commands/update-loom.md
TAB=$(printf '\t')

kv() { printf '%s\n' "$OUT" | sed -n "s/^$1=//p" | head -1; }
firstline() { printf '%s\n' "$OUT" | sed -n '1p'; }
cands() { printf '%s\n' "$OUT" | sed -n 's/^candidate=//p'; }
ncands() { printf '%s\n' "$OUT" | grep -c '^candidate='; }
dash_n() { [ -x /bin/dash ] || return 0; /bin/dash -n "$1"; }
cg() { git -C "$W_CUST" "$@"; }
cc() { cg add -A >/dev/null 2>&1 && cg commit -q --allow-empty -m "$1"; }
ug() { git -C "$W_UP" "$@"; }
nw() {
  nw_d=$(ul_t_tmp) || return 1
  ul_t_world "$nw_d" || { echo "FAIL  fixture world could not be built"; fail=1; return 1; }
}
run() { ul_t_run_engine "$@"; }
pl() { ul_t_run_engine --plan; }
ST() { ul_t_state; }
NC() { ul_t_notes_col "$1" "$2"; }
isnote() { [ -n "$(NC "$1" 1)" ]; }
NOTES=plugins/loom-maintenance/updates
nblob() { ug rev-parse "HEAD:$NOTES/7.0.0/$1.md"; }
LADDER=amendments-ladder-plus-three
GUIDE=fixture-doc-guidance
FOLLOW=fixture-doc-followup
HOOKS=hooks-guard-dangerous

# =================================================================== 0. syntax
ul_t_check "case file passes sh -n" sh -n "$here/cases-phase4.sh"
ul_t_check "case file passes dash -n" dash_n "$here/cases-phase4.sh"
ul_t_check "engine passes sh -n" sh -n "$ENG_SRC"
ul_t_check "engine passes dash -n" dash_n "$ENG_SRC"
ul_t_check "common library passes sh -n" sh -n "$COMMON"
ul_t_check "common library passes dash -n" dash_n "$COMMON"

# ============================================ 1. --detect-base: the top candidates
# Upstream gets three more commits that differ only in .docs/guides/FIXTURE.md; the
# customer's tree is made equal to the middle one plus one harness file of its own and
# loses its pointer, so every commit differs by at least one file and none is exact.
nw || ul_t_done
U3=$(ul_t_edit "$W_UP" .docs/guides/FIXTURE.md "version three" "upstream three")
U4=$(ul_t_edit "$W_UP" .docs/guides/FIXTURE.md "version four" "upstream four")
U5=$(ul_t_edit "$W_UP" .docs/guides/FIXTURE.md "version five" "upstream five")
cg fetch -q --no-tags "$W_UP" "+refs/heads/main:refs/loom-upstream/main"
cg read-tree --reset -u "$U4"
printf 'mine\n' > "$W_CUST/.docs/guides/MINE.md"
cc "customer: upstream four plus a harness file of their own, no pointer"
run --detect-base
ul_t_check "top3: exits 0" ul_t_eq "$RC" 0
ul_t_check "top3: the first line is unchanged (closest <best sha> <n>)" ul_t_eq "$(firstline)" "closest $U4 1"
ul_t_check "top3: exactly three candidate lines" ul_t_eq "$(ncands)" 3
ul_t_check "top3: best first, the OLDEST on a tie (a too-new base would hide upstream changes)" ul_t_eq "$(cands | tr '\n' ',')" "$U4 1,$W_HEAD 2,$U3 2,"
ul_t_check "top3: the candidate lines come straight after the verdict" ul_t_eq "$(printf '%s\n' "$OUT" | sed -n '2,4p' | grep -c '^candidate=')" 3
ul_t_check "top3: the first candidate is the verdict's commit and count" ul_t_eq "$(cands | sed -n '1p')" "$(firstline | sed 's/^closest //')"
ul_t_check "top3: the candidates are distinct commits" ul_t_eq "$(cands | cut -d' ' -f1 | sort -u | wc -l | tr -d ' ')" 3
ul_t_check "top3: every candidate is reachable from upstream" ul_t_eq "$(cands | cut -d' ' -f1 | while read -r c; do cg merge-base --is-ancestor "$c" refs/loom-upstream/main && echo ok; done | wc -l | tr -d ' ')" 3
ul_t_check "top3: counts never decrease down the list" ul_t_eq "$(cands | cut -d' ' -f2 | awk 'NR > 1 && $1 < prev { bad = 1 } { prev = $1 } END { print bad + 0 }')" 0
ul_t_check "top3: recorded= still follows" ul_t_eq "$(kv recorded)" missing
ul_t_check "top3: shallow= still follows" ul_t_eq "$(kv shallow)" no
ul_t_check "top3: --plan still stops on the single closest line" ul_t_has "$(ul_t_run_engine --plan; printf '%s' "$OUT")" "^result=aborted reason=base unconfirmed; run --set-base $U4 unchanged=yes$"

# fewer than three when the history is short: the stock world has two commits
nw
printf '%s\n' "not-a-sha" > "$W_CUST/.sdd-sync-ref"; cc "garbage stamp"
run --detect-base
ul_t_check "short history: the first line is unchanged" ul_t_eq "$(firstline)" "closest $W_BASE 2"
ul_t_check "short history: two candidates, not three" ul_t_eq "$(ncands)" 2
ul_t_check "short history: the best is first" ul_t_eq "$(cands | sed -n '1p')" "$W_BASE 2"
ul_t_check "short history: the other is upstream's head" ul_t_eq "$(cands | sed -n '2p' | cut -d' ' -f1)" "$W_HEAD"
ul_t_check "short history: its count is no better than the best" ul_t_eq "$([ "$(cands | sed -n '2p' | cut -d' ' -f2)" -ge 2 ] && echo yes)" yes

# an exact match is unchanged: the walk stops there and it is the only candidate
nw
cg rm -q -f .logic-loom/memory/amendments.md
cg checkout -q "$W_BASE" -- .docs/guides/FIXTURE.md
cg rm -q -f .sdd-sync-ref
cc "harness files back to commit 1; pointer removed"
run --detect-base
ul_t_check "exact: the first line is unchanged (closest <sha> 0)" ul_t_eq "$(firstline)" "closest $W_BASE 0"
ul_t_check "exact: it is the only candidate" ul_t_eq "$(cands | tr '\n' ',')" "$W_BASE 0,"

# the other verdicts print no candidates
nw
run --detect-base
ul_t_check "recorded: first line unchanged" ul_t_eq "$(firstline)" "recorded $W_BASE"
ul_t_check "recorded: no candidate lines" ul_t_eq "$(ncands)" 0
nw
EC=$(ul_t_tmp)/eng; mkdir -p "$EC"; cp "$UL_T_ENGDIR"/*.sh "$EC/" 2>/dev/null
cg rm -r -q -f .logic-loom plugins .claude .docs features .sdd-sync-ref
cc "no harness at all"
ENGINE=$EC/update-loom.sh
run --upstream-url "$W_UP" --i-am-pointing-at-a-fork --detect-base
ul_t_check "none: first line unchanged" ul_t_eq "$(firstline)" none
ul_t_check "none: no candidate lines" ul_t_eq "$(ncands)" 0

# the contract header documents the new key
ul_t_check "header documents candidate=<sha> <n>" grep -qF 'candidate=<sha> <n>' "$COMMON"

# ===================================================== 2. --plan: snoozed=<n>
nw || ul_t_done
pl
ul_t_check "snoozed: default plan succeeds" ul_t_eq "$(kv result)" planned
ul_t_check "snoozed: snoozed=0 is always printed" ul_t_eq "$(kv snoozed)" 0
ul_t_check "snoozed: no snoozed_ids line when none" ul_t_eq "$(kv snoozed_ids)" ""
ul_t_check "snoozed: the notes= line is untouched" ul_t_has "$OUT" '^notes=5 groups=4 blocked=0 twoway=1$'

nw
ul_t_ledger_append "$W_CUST" $GUIDE declined "$(nblob $GUIDE)"
pl
ul_t_check "snoozed: a declined note with unchanged text counts" ul_t_eq "$(kv snoozed)" 1
ul_t_check "snoozed: its id is listed" ul_t_eq "$(kv snoozed_ids)" "$GUIDE"
ul_t_check "snoozed: the count agrees with notes.tsv column 12" ul_t_eq "$(awk -F'\t' '$12 == "yes" { n++ } END { print n + 0 }' "$(ST)/notes.tsv")" 1
ul_t_check "snoozed: the note is still in notes.tsv (the skill decides it)" ul_t_eq "$(NC $GUIDE 12):$(NC $GUIDE 6)" "yes:yes"
ul_t_check "snoozed: the dependent note is not itself counted" ul_t_eq "$(NC $FOLLOW 12)" no
pl_rev() { ul_t_run_engine --plan --revisit; }
pl_rev
ul_t_check "revisit: planned" ul_t_eq "$(kv result)" planned
ul_t_check "revisit: snoozed=0" ul_t_eq "$(kv snoozed)" 0
ul_t_check "revisit: no snoozed_ids line" ul_t_eq "$(kv snoozed_ids)" ""
ul_t_check "revisit: the note is offered again, as declined-before" ul_t_eq "$(NC $GUIDE 6):$(NC $GUIDE 12)" "yes:no"
ul_t_check "revisit: it is a real row of notes.tsv" isnote $GUIDE
ul_t_run_engine --revisit --plan
ul_t_check "revisit: the flag works before the subcommand too" ul_t_eq "$(kv snoozed)" 0

# two snoozed notes: a project-data note that was declined (not declined-final) counts too
nw
ul_t_ledger_append "$W_CUST" $GUIDE declined "$(nblob $GUIDE)"
ul_t_ledger_append "$W_CUST" $LADDER declined "$(nblob $LADDER)"
pl
ul_t_check "snoozed: two declined notes are counted" ul_t_eq "$(kv snoozed)" 2
ul_t_check "snoozed: both ids are listed in notes.tsv order" ul_t_eq "$(kv snoozed_ids)" "$LADDER,$GUIDE"

# a decline-final note is never counted as snoozed
nw
ul_t_ledger_append "$W_CUST" $LADDER declined-final "$(nblob $LADDER)"
pl
ul_t_check "decline-final: planned" ul_t_eq "$(kv result)" planned
ul_t_check "decline-final: not counted as snoozed" ul_t_eq "$(kv snoozed)" 0
ul_t_check "decline-final: not listed" ul_t_eq "$(kv snoozed_ids)" ""
ul_t_check "decline-final: not offered at all" ul_t_not isnote $LADDER
pl_rev
ul_t_check "decline-final: still not offered under --revisit" ul_t_not isnote $LADDER
ul_t_check "decline-final: still snoozed=0 under --revisit" ul_t_eq "$(kv snoozed)" 0

# a changed note text, an applied note and a held note are not snoozed
nw
ul_t_ledger_append "$W_CUST" $GUIDE declined "$(nblob $GUIDE)"
printf '\nA later edit to the note text.\n' >> "$W_UP/$NOTES/7.0.0/$GUIDE.md"
ul_t_commit "$W_UP" "edit the guidance note" >/dev/null
pl
ul_t_check "changed text: not snoozed" ul_t_eq "$(kv snoozed)" 0
nw
ul_t_ledger_append "$W_CUST" $GUIDE applied "$(nblob $GUIDE)"
ul_t_ledger_append "$W_CUST" $HOOKS held "$(nblob $HOOKS)"
pl
ul_t_check "applied or held: not snoozed" ul_t_eq "$(kv snoozed)" 0

# uptodate: when every offered note is snoozed, no other note is offered and no plan row
# is pending, the copy is up to date; the snoozed lines still print so the skill can say
# what was skipped. The fixture's own notes all pass once the customer equals upstream's
# head, so one extra note whose check always fails supplies the snoozed note.
P4=p4-always-failing
up_p4_note() {
  {
    printf -- '---\nid: %s\ntitle: Always failing\npurpose: A note whose check never passes.\ntouches:\n  - .docs/guides/FIXTURE.md\nadds: []\nrequires: []\nsafety: false\ndone-when:\n  - "never"\ncheck: %s.check.sh\nproject-data: false\n---\n\nBody.\n' "$P4" "$P4"
  } > "$W_UP/$NOTES/7.0.0/$P4.md"
  printf '#!/bin/sh\nprintf "hint=not yet\\n"\nexit 1\n' > "$W_UP/$NOTES/7.0.0/$P4.check.sh"
  ul_t_commit "$W_UP" "note $P4" >/dev/null
}
P4S=p4-safety-failing
up_p4s_note() { # the same note, but a safety note
  {
    printf -- '---\nid: %s\ntitle: Safety always failing\npurpose: A safety note whose check never passes.\ntouches:\n  - .docs/guides/FIXTURE.md\nadds: []\nrequires: []\nsafety: true\ndone-when:\n  - "never"\ncheck: %s.check.sh\nproject-data: false\n---\n\nBody.\n' "$P4S" "$P4S"
  } > "$W_UP/$NOTES/7.0.0/$P4S.md"
  printf '#!/bin/sh\nprintf "hint=not yet\\n"\nexit 1\n' > "$W_UP/$NOTES/7.0.0/$P4S.check.sh"
  ul_t_commit "$W_UP" "note $P4S" >/dev/null
}
# the customer becomes upstream's head (nothing pending), pointer still at the base
equal_to_head() {
  cg fetch -q --no-tags "$W_UP" "+refs/heads/main:refs/loom-upstream/main"
  cg read-tree --reset -u "$(ug rev-parse HEAD)"
  printf '%s\n' "$W_BASE" > "$W_CUST/.sdd-sync-ref"
  cc "customer tree equals upstream's head; pointer still at the base"
}
applied_fixture() { for af_i in "$@"; do ul_t_ledger_append "$W_CUST" "$af_i" applied "$(nblob "$af_i")"; done; }
pending_rows() { awk -F'\t' '$2 != "keep" && $2 != "excluded" && $2 != "adopter-owned" { n++ } END { print n + 0 }' "$(ST)/plan.tsv"; }

nw
up_p4_note
equal_to_head
applied_fixture $LADDER $GUIDE $FOLLOW $HOOKS settings-ask-restore
ul_t_ledger_append "$W_CUST" $P4 declined "$(nblob $P4)"
pl
ul_t_check "uptodate: planned" ul_t_eq "$(kv result)" planned
ul_t_check "uptodate: no plan row is pending" ul_t_eq "$(pending_rows)" 0
ul_t_check "uptodate: the one offered note is snoozed" ul_t_eq "$(kv notes | cut -d' ' -f1):$(kv snoozed):$(kv snoozed_ids)" "1:1:$P4"
ul_t_check "uptodate: every offered note snoozed, nothing pending: uptodate=yes" ul_t_eq "$(kv uptodate)" yes
pl_rev
ul_t_check "uptodate: --revisit offers the note again (notes=1)" ul_t_eq "$(kv notes | cut -d' ' -f1)" 1
ul_t_check "uptodate: --revisit is not up to date" ul_t_eq "$(kv uptodate)" ""
ul_t_check "uptodate: --revisit reads snoozed=0" ul_t_eq "$(kv snoozed)" 0
# a safety note is never snoozed, even with a hand-edited declined ledger row: it is
# offered, counted as offered, and the plan is not up to date
nw
up_p4s_note
equal_to_head
applied_fixture $LADDER $GUIDE $FOLLOW $HOOKS settings-ask-restore
ul_t_ledger_append "$W_CUST" $P4S declined "$(nblob $P4S)"
pl
ul_t_check "safety: planned" ul_t_eq "$(kv result)" planned
ul_t_check "safety: the safety note is offered through its failing check" ul_t_eq "$(NC $P4S 3):$(NC $P4S 11):$(NC $P4S 6)" "true:b:yes"
ul_t_check "safety: ... and is not snoozed" ul_t_eq "$(NC $P4S 12)" no
ul_t_check "safety: snoozed=0 and no snoozed_ids" ul_t_eq "$(kv snoozed):$(kv snoozed_ids)" "0:"
ul_t_check "safety: one note is offered and the plan is not up to date" ul_t_eq "$(kv notes | cut -d' ' -f1):$(kv uptodate)" "1:"
pl_rev
ul_t_check "safety: --revisit changes nothing for it" ul_t_eq "$(kv snoozed):$(NC $P4S 12):$(kv uptodate)" "0:no:"
nw
ul_t_ledger_append "$W_CUST" $HOOKS declined "$(nblob $HOOKS)"
pl
ul_t_check "safety: a declined stock safety note is not snoozed either" ul_t_eq "$(NC $HOOKS 12):$(kv snoozed)" "no:0"
# another note is offered besides the snoozed one: not up to date
nw
up_p4_note
equal_to_head
applied_fixture $LADDER $FOLLOW $HOOKS settings-ask-restore
ul_t_ledger_append "$W_CUST" $P4 declined "$(nblob $P4)"
pl
ul_t_check "uptodate: a second offered note is present" ul_t_eq "$(kv notes | cut -d' ' -f1):$(kv snoozed)" "2:1"
ul_t_check "uptodate: not up to date while another note is offered" ul_t_eq "$(kv uptodate)" ""
# a plan row is pending: not up to date even though the only offered note is snoozed
nw
up_p4_note
equal_to_head
printf 'a line of my own\n' >> "$W_CUST/.docs/guides/FIXTURE-2.md"; cc "customer edits a file upstream also has"
applied_fixture $LADDER $GUIDE $FOLLOW $HOOKS settings-ask-restore
ul_t_ledger_append "$W_CUST" $P4 declined "$(nblob $P4)"
pl
ul_t_check "uptodate: a plan row is pending" ul_t_eq "$([ "$(pending_rows)" -gt 0 ] && echo yes)" yes
ul_t_check "uptodate: ... and the only offered note is the snoozed one" ul_t_eq "$(kv notes | cut -d' ' -f1):$(kv snoozed)" "1:1"
ul_t_check "uptodate: a pending plan row means not up to date" ul_t_eq "$(kv uptodate)" ""

# the contract header documents the new keys and column
ul_t_check "header documents snoozed=<n>" grep -qF 'snoozed=<n>' "$COMMON"
ul_t_check "header documents snoozed_ids=" grep -qF 'snoozed_ids=' "$COMMON"
ul_t_check "header documents notes.tsv column 12" grep -qF 'TAB snoozed(yes|no)' "$COMMON"

# ===================================================== 3. the skill and the command
ul_t_check "skill exists" test -f "$SKILL"
ul_t_check "command exists" test -f "$CMD"
# Step 1: the candidate question
ul_t_check "skill step 1: reads the candidate= lines" grep -qF 'candidate=' "$SKILL"
ul_t_check "skill step 1: shows date and subject read-only" grep -qF "git log -1 --date=short --format='%ad %s'" "$SKILL"
ul_t_check "skill step 1: offers None of these" grep -qF 'None of these' "$SKILL"
ul_t_check "skill step 1: a choice goes to --set-base" grep -qF -- '--set-base <sha>' "$SKILL"
ul_t_check "skill step 1: the old single-commit question is gone" ul_t_not grep -qF 'Yes, that is where my copy started' "$SKILL"
ul_t_check "skill step 1: lists the differing files with a read-only git diff" grep -qF 'git diff --name-only <sha> HEAD' "$SKILL"
ul_t_check "skill step 1: says if unsure pick the older one" grep -qF 'If unsure, pick the older one' "$SKILL"
ul_t_check "skill step 1: uses the older-git date format" grep -qF "git log -1 --date=short --format='%ad %s'" "$SKILL"
ul_t_check "skill step 1: no %cs left" ul_t_not grep -qF '%cs' "$SKILL"
ul_t_check "skill step 1: stop route names KNOWN_ISSUES.md" grep -qF 'KNOWN_ISSUES.md' "$SKILL"
ul_t_check "skill step 1: stop route names update-bootstrap" grep -qF 'update-bootstrap' "$SKILL"
# Step 2/3: the revisit reminder
ul_t_check "skill step 2: reads snoozed=" grep -qF 'snoozed=' "$SKILL"
ul_t_check "skill step 3: the reminder sentence is there" grep -qF 'run `/update-loom revisit` to see them again' "$SKILL"
ul_t_check "skill step 3: the reminder begins as specified" grep -qF 'You skipped N improvement(s) earlier;' "$SKILL"
ul_t_check "skill step 3: silent when snoozed is 0" grep -qF 'snoozed=0' "$SKILL"
ul_t_check "skill step 3: snoozed notes are decided decline, never asked" grep -qF 'snoozed=yes' "$SKILL"
ul_t_check "skill step 0: routes /update-loom revisit" grep -qF '`/update-loom revisit`' "$SKILL"
ul_t_check "skill step 2: --revisit is passed to --plan for a revisit only" grep -qF 'Add `--revisit` only' "$SKILL"
ul_t_check "skill step 3: a revisited note gets Still skip / Take it now" grep -qF 'Still skip' "$SKILL"
ul_t_check "skill step 2: the uptodate branch relays the skipped line when snoozed is above 0" grep -qF 'before "You are up to date."' "$SKILL"
# Step 6 and Step 10: the declined list
ul_t_check "skill: 'Kept as you made it' is in step 6 and step 10" ul_t_eq "$([ "$(grep -cF 'Kept as you made it' "$SKILL")" -ge 2 ] && echo yes)" yes
ul_t_check "skill step 10: says how to take them later" grep -qF 'take any of them later' "$SKILL"
ul_t_check "skill step 10: says which declines are permanent" grep -qF 'cannot be revisited' "$SKILL"
ul_t_check "skill step 10: names decline-final as the permanent kind" grep -qF 'decline-final' "$SKILL"
# decline-final for a note with no check, and the revisit wording for a blocked safety note
ul_t_check "skill: a no-check note is always decline-final, never plain decline" grep -qF 'never plain `decline`' "$SKILL"
ul_t_check "skill step 10: never points a permanent decline at /update-loom revisit" grep -qF 'Never mention `/update-loom revisit` for these' "$SKILL"
ul_t_check "skill step 3: the blocked-safety hint names /update-loom revisit" grep -qF 'suggest `/update-loom revisit`' "$SKILL"
ul_t_check "skill step 3: the old 'running again with --revisit' wording is gone" ul_t_not grep -qF 'running again with `--revisit`' "$SKILL"
# the command
ul_t_check "command: documents /update-loom revisit" grep -qF '/update-loom revisit' "$CMD"
ul_t_check "command: the old flag spelling is gone from Usage" ul_t_not grep -qF '/update-loom --revisit' "$CMD"

ul_t_done
