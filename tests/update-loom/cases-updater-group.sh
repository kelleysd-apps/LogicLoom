#!/bin/sh
# Cases for LOOM-0076: an adopted copy whose only usable receipt run is
# `npx logicloom update-bootstrap` (receipt run `only: ["updater"]`) must still get
# updates to the updater itself.
#
# The channel map files the bundle paths under group `harness`, so a receipt that
# names only `updater` used to make EVERY harness path adopter-owned, the bundle
# included. The rule now:
#   1  a receipt union containing `updater` installs the BUNDLE paths -- the paths
#      plugins/loom-maintenance/updates/BUNDLE.sha256 lists (the copy at HEAD and
#      upstream's copy), plus BUNDLE.sha256 itself;
#   2  it installs nothing else: every other harness path of that copy stays
#      adopter-owned (it never received them) until a real `init`;
#   3  a receipt with `harness` and no `updater` behaves exactly as before;
#   and a receipt naming both installs everything `harness` does.
# POSIX sh. Prints PASS/FAIL lines; exit status is the overall result.
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$here/lib.sh"

ENG_SRC=$UL_T_ENGDIR/update-loom.sh
TAB=$(printf '\t')

kv() { printf '%s\n' "$OUT" | sed -n "s/^$1=//p" | head -1; }
dash_n() { [ -x /bin/dash ] || return 0; /bin/dash -n "$1"; }
cg() { git -C "$W_CUST" "$@"; }
cc() { cg add -A >/dev/null 2>&1 && cg commit -q --allow-empty -m "$1"; }
ug() { git -C "$W_UP" "$@"; }
nw() {
  nw_d=$(ul_t_tmp) || return 1
  ul_t_world "$nw_d" || { echo "FAIL  fixture world could not be built"; fail=1; return 1; }
}
pl() { ul_t_run_engine --plan; }
ST() { ul_t_state; }
prow() { ul_t_plan_row "$1"; }
up_commit() { ul_t_commit "$W_UP" "$1" >/dev/null; }

NOTES=plugins/loom-maintenance/updates
BUNDLE=$NOTES/BUNDLE.sha256
JF=plugins/loom-maintenance/scripts/json-flat.sh        # in the bundle at both ends
CMD=.claude/commands/update-loom.md                      # added upstream, listed in upstream's bundle only
LISTED_NOTE=$NOTES/7.0.0/hooks-guard-dangerous.md        # a note listed in upstream's bundle only
UNLISTED_NOTE=$NOTES/7.0.0/settings-ask-restore.md       # a note the bundle does not list
OTHER_CMD=.claude/commands/other.md                      # added upstream, NOT in any bundle (group harness)
OTHER_PLUGIN=plugins/loom-orchestrator/README.md         # a plugin path outside the bundle
GUARD=.claude/hooks/guard-dangerous-commands.sh          # group hooks
EDITED_DOC=.docs/guides/FIXTURE.md                       # group harness, edited on both sides
NEW_DOC=.docs/guides/FIXTURE-2.md                        # group harness, new upstream

# A world whose customer is an adopted install with the given receipt `only` list, and
# whose upstream moved on: a bundle script edited, new files added (one of them listed
# in upstream's new BUNDLE.sha256), the bundle rewritten.
scenario() { # ONLY-JSON
  nw || return 1
  printf '%s\n' "{\"schema\":\"logicloom/adopt-receipt@1\",\"runs\":[{\"status\":\"complete\",\"only\":$1}]}" > "$W_CUST/.logicloom-adopt-receipt.json"
  cc "adopt receipt $1"
  printf '# edited upstream\n' >> "$W_UP/$JF"
  mkdir -p "$W_UP/.claude/commands" "$W_UP/plugins/loom-orchestrator"
  printf 'the update command\n' > "$W_UP/$CMD"
  printf 'another command\n' > "$W_UP/$OTHER_CMD"
  printf 'readme\n' > "$W_UP/$OTHER_PLUGIN"
  {
    cat "$W_UP/$BUNDLE"
    printf '%s  %s\n' "$(ul_t_sha256 "$W_UP/$CMD")" "$CMD"
    printf '%s  %s\n' "$(ul_t_sha256 "$W_UP/$LISTED_NOTE")" "$LISTED_NOTE"
  } > "$W_UP/$BUNDLE.new"
  mv "$W_UP/$BUNDLE.new" "$W_UP/$BUNDLE"
  up_commit "upstream moves the updater and adds files"
  pl
}
row_is() { # NAME PATH CLASS PROPOSED DETAIL
  ul_t_check "$1" ul_t_eq "$(prow "$2")" "$3${TAB}$4${TAB}$5"
}
row_cp() { # NAME PATH CLASS PROPOSED
  ul_t_check "$1" ul_t_eq "$(prow "$2" | cut -f1,2)" "$3${TAB}$4"
}

# =================================================================== 0. syntax
ul_t_check "case file passes sh -n" sh -n "$here/cases-updater-group.sh"
ul_t_check "case file passes dash -n" dash_n "$here/cases-updater-group.sh"
ul_t_check "engine passes sh -n" sh -n "$ENG_SRC"
ul_t_check "engine passes dash -n" dash_n "$ENG_SRC"

# ====================================== 1 and 2. an updater-only receipt (update-bootstrap)
scenario '["updater"]' || ul_t_done
ul_t_check "updater only: the channel is adopted" ul_t_eq "$(ul_t_run_engine --selftest-channel; kv channel)" adopted
ul_t_check "updater only: the groups are exactly updater" ul_t_eq "$(ul_t_run_engine --selftest-channel; kv groups)" updater
pl
ul_t_check "updater only: the plan runs" ul_t_eq "$(kv result)" planned
row_is "updater only: a bundle script is the updater's own file (take/apply)" "$JF" take apply upstream-owned
row_is "updater only: BUNDLE.sha256 itself is a member (take/apply)" "$BUNDLE" take apply upstream-owned
row_cp "updater only: a path only upstream's bundle lists is a member too" "$CMD" add apply
row_is "updater only: ... a note upstream's bundle lists arrives" "$LISTED_NOTE" add apply upstream-owned
row_is "updater only: a note the bundle does not list stays adopter-owned" "$UNLISTED_NOTE" adopter-owned skip "group harness not installed"
row_is "updater only: a harness command outside the bundle stays adopter-owned" "$OTHER_CMD" adopter-owned skip "group harness not installed"
row_is "updater only: a plugin path outside the bundle stays adopter-owned" "$OTHER_PLUGIN" adopter-owned skip "group harness not installed"
row_is "updater only: a new harness doc stays adopter-owned" "$NEW_DOC" adopter-owned skip "group harness not installed"
row_is "updater only: a harness doc edited on both sides is adopter-owned, not merged" "$EDITED_DOC" adopter-owned skip "group harness not installed"
row_is "updater only: a hook stays adopter-owned (group hooks)" "$GUARD" adopter-owned skip "group hooks not installed"
ul_t_check "updater only: no non-bundle harness path is planned for writing" ul_t_eq "$(awk -F'\t' -v a="$OTHER_CMD" -v b="$OTHER_PLUGIN" -v c="$NEW_DOC" -v d="$EDITED_DOC" -v e="$GUARD" '($1 == a || $1 == b || $1 == c || $1 == d || $1 == e) && $3 != "skip" { n++ } END { print n + 0 }' "$(ST)/plan.tsv")" 0

# ---- 3. a receipt with harness and no updater behaves exactly as it did
scenario '["harness","hooks"]' || ul_t_done
row_is "harness+hooks: a bundle script is classified as before (take/apply)" "$JF" take apply upstream-owned
row_is "harness+hooks: BUNDLE.sha256 is classified as before (take/apply)" "$BUNDLE" take apply upstream-owned
row_cp "harness+hooks: a path upstream's bundle lists is added" "$CMD" add apply
row_cp "harness+hooks: a harness command outside the bundle is added too" "$OTHER_CMD" add apply
row_cp "harness+hooks: a plugin path outside the bundle is added too" "$OTHER_PLUGIN" add apply
row_cp "harness+hooks: a harness doc is classified (merged-clean/apply)" "$EDITED_DOC" merged-clean apply
row_cp "harness+hooks: a new harness doc is added" "$NEW_DOC" add apply
row_cp "harness+hooks: a hook is classified" "$GUARD" add apply
row_is "harness+hooks: an unlisted note arrives" "$UNLISTED_NOTE" add apply upstream-owned

scenario '["harness"]' || ul_t_done
row_is "harness only: the hooks group is still not installed" "$GUARD" adopter-owned skip "group hooks not installed"
row_is "harness only: a bundle script is classified as before (take/apply)" "$JF" take apply upstream-owned
row_cp "harness only: a harness doc is added" "$NEW_DOC" add apply

# ---- a receipt naming both
scenario '["updater","harness"]' || ul_t_done
row_is "updater+harness: a bundle script (take/apply)" "$JF" take apply upstream-owned
row_cp "updater+harness: a harness command outside the bundle is added" "$OTHER_CMD" add apply
row_cp "updater+harness: a harness doc is merged" "$EDITED_DOC" merged-clean apply
row_is "updater+harness: hooks are still not installed" "$GUARD" adopter-owned skip "group hooks not installed"

scenario '["updater","hooks"]' || ul_t_done
row_is "updater+hooks: a bundle script (take/apply)" "$JF" take apply upstream-owned
row_cp "updater+hooks: a hook is classified" "$GUARD" add apply
row_is "updater+hooks: a harness doc stays adopter-owned" "$NEW_DOC" adopter-owned skip "group harness not installed"
row_is "updater+hooks: a harness command outside the bundle stays adopter-owned" "$OTHER_CMD" adopter-owned skip "group harness not installed"

# two runs: update-bootstrap first, a real init later adds harness (the union)
nw || ul_t_done
printf '%s\n' '{"schema":"logicloom/adopt-receipt@1","runs":[{"at":"a","status":"complete","only":["updater"]},{"at":"b","status":"complete","only":["harness"]}]}' > "$W_CUST/.logicloom-adopt-receipt.json"
cc "two runs"
printf '# edited upstream\n' >> "$W_UP/$JF"
printf 'doc\n' > "$W_UP/$NEW_DOC"
up_commit "upstream edits"
pl
row_is "two runs: the union installs a bundle script" "$JF" take apply upstream-owned
row_cp "two runs: ... and the harness group" "$NEW_DOC" add apply

# an aborted init run adds nothing: only the completed update-bootstrap run counts
nw || ul_t_done
printf '%s\n' '{"schema":"logicloom/adopt-receipt@1","runs":[{"at":"a","status":"complete","only":["updater"]},{"at":"b","status":"aborted","only":["harness"]}]}' > "$W_CUST/.logicloom-adopt-receipt.json"
cc "aborted init"
printf '# edited upstream\n' >> "$W_UP/$JF"
printf 'doc\n' > "$W_UP/$NEW_DOC"
up_commit "upstream edits"
pl
row_is "aborted init: the completed updater run still installs the bundle" "$JF" take apply upstream-owned
row_is "aborted init: ... and nothing of the aborted run" "$NEW_DOC" adopter-owned skip "group harness not installed"

# a hooks-group path that upstream's BUNDLE.sha256 LISTS: an updater-only copy never received the
# hooks group, so the bundle exception (harness group only) must not make it installed
nw || ul_t_done
printf '%s\n' '{"schema":"logicloom/adopt-receipt@1","runs":[{"status":"complete","only":["updater"]}]}' > "$W_CUST/.logicloom-adopt-receipt.json"
cc "updater-only receipt"
printf '# edited upstream\n' >> "$W_UP/$JF"
mkdir -p "$W_UP/.claude/hooks"
printf '# guard, edited upstream\n' >> "$W_UP/$GUARD"
{
  cat "$W_UP/$BUNDLE"
  printf '%s  %s\n' "$(ul_t_sha256 "$W_UP/$GUARD")" "$GUARD"
} > "$W_UP/$BUNDLE.new"
mv "$W_UP/$BUNDLE.new" "$W_UP/$BUNDLE"
up_commit "upstream bundle lists a hooks-group path"
pl
ul_t_check "updater only: upstream's bundle really lists the hooks path" grep -q " $GUARD\$" "$W_UP/$BUNDLE"
row_is "updater only: a hooks-group path LISTED in upstream's bundle stays adopter-owned" "$GUARD" adopter-owned skip "group hooks not installed"
row_is "updater only: ... while a harness-group bundle path in the same plan still arrives" "$JF" take apply upstream-owned
row_is "updater only: ... and BUNDLE.sha256 itself still arrives" "$BUNDLE" take apply upstream-owned

ul_t_done
