#!/bin/sh
# Cases for LOOM-0077, the four engine items carried out of the Phase 3 and Phase 4
# reviews (each case below failed against the engine before its fix):
#   i    a forced unlock after a SIGKILL (also reached through --status' heal_stale) puts
#        back exactly the modes a persisted list (state/lock-modes, written BEFORE any
#        chmod) recorded, so a deliberately read-only backup stays read-only; with no
#        list it changes nothing it cannot prove it changed and warns instead
#   ii   a landed staged commit whose .applied record is genuinely absent has an exit:
#        --finish --no-record clears the retry state, says the post-landing checks did
#        not run, and is refused in every other state (record present, record read
#        failure, not landed, nothing staged); --no-record goes with --finish only
#   iii  stage.info with no staged marker and no worktree is an orphan: --abandon and
#        the heal remove it and say cleaned=stage.info
#   iv   a note decided `decline` whose latest ledger row is already `declined` with the
#        same note blob writes no new ledger row; a different blob or outcome still does
#   v    review follow-ups: --finish --no-record names the pre-update tag and says --undo
#        cannot reach the update; a lock-modes list line that is malformed or points outside
#        the state directory changes nothing and warns; a decline whose note blob could not
#        be read (`-`) still writes its ledger row
# POSIX sh. Prints PASS/FAIL lines; exit status is the overall result.
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$here/lib.sh"

ENG_SRC=$UL_T_ENGDIR/update-loom.sh
COMMON=$UL_T_ENGDIR/update-loom-common.sh
SKILL=$UL_T_ROOT/plugins/loom-maintenance/skills/update-loom/SKILL.md
TAB=$(printf '\t')

kv() { printf '%s\n' "$OUT" | sed -n "s/^$1=//p" | head -1; }
res() { printf '%s\n' "$OUT" | sed -n 's/^result=\([^ ]*\).*/\1/p' | head -1; } # the verdict word of a result= line that carries more fields
dash_n() { [ -x /bin/dash ] || return 0; /bin/dash -n "$1"; }
ne() { [ "$1" != "$2" ]; }
cg() { git -C "$W_CUST" "$@"; }
ug() { git -C "$W_UP" "$@"; }
cc() { cg add -A >/dev/null 2>&1 && cg commit -q --allow-empty -m "$1"; }
nw() {
  nw_d=$(ul_t_tmp) || return 1
  ul_t_world "$nw_d" || { echo "FAIL  fixture world could not be built"; fail=1; return 1; }
}
ST() { ul_t_state; }
WT() { ul_t_wt; }
pl() { ul_t_run_engine --plan; }
asv() { ul_t_run_engine --adapt-save "$1" "$2" "$3"; }
stg() { ul_t_run_engine --stage "$1"; }
fin() { ul_t_run_engine --finish; }
und() { ul_t_run_engine --undo "$@"; }
show() { cg show "$1:$2" 2>/dev/null; }
NC() { ul_t_notes_col "$1" "$2"; }

SET=.claude/settings.json
AMD=.logic-loom/memory/amendments.md
LEDGER=.logic-loom/memory/update-ledger.tsv
HOOKS=hooks-guard-dangerous
SETASK=settings-ask-restore
GUIDE=fixture-doc-guidance
FOLLOW=fixture-doc-followup
LADDER=amendments-ladder-plus-three
NOTES=plugins/loom-maintenance/updates/7.0.0
BD=$(ul_t_tmp)

mkdec() { # FILE
  ul_t_decisions "$1" \
    "$SET${TAB}adapted" "$AMD${TAB}hold" \
    "note:$HOOKS${TAB}apply" "note:$SETASK${TAB}apply" "note:$GUIDE${TAB}apply" \
    "note:$FOLLOW${TAB}apply" "note:$LADDER${TAB}apply" "note:_unnoted${TAB}apply"
}
setup() { # a world with the governance stub, planned, good settings saved, default decisions
  nw || return 1
  ul_t_add_gov_stub "$W_CUST"
  pl
  ul_t_settings_variant good "$BD/good.json"
  asv $SET "$BD/good.json" $HOOKS,$SETASK
  mkdec "$BD/d.tsv"
}
can_block() { # 0 when a read-only file really blocks this user (not root)
  cb_d=$(ul_t_tmp) || return 1
  chmod 555 "$cb_d"
  if ( : > "$cb_d/x" ) 2>/dev/null; then chmod 755 "$cb_d"; return 1; fi
  chmod 755 "$cb_d"
  return 0
}
modes() { ls -ld "$1" | cut -c1-10; }
# the engine with a directory of command shims first on PATH (any command, not only git)
run_with_path() { # DIR ARGS... : stdout+stderr into OUT, exit code into RC
  rp_d=$1; shift
  OUT=$(cd "$W_CUST" && PATH="$rp_d:$PATH" LOOM_UPDATE_SH="$SH" "$SH" "$ENGINE" "$@" </dev/null 2>&1)
  RC=$?
}
mine_fixture() { # lay down a backup tree like a finished update left, with distinct modes
  mkdir -p "$(ST)/mine/u1"
  printf 'a\n' > "$(ST)/mine/u1/ro.txt"
  printf 'b\n' > "$(ST)/mine/u1/gw.txt"
  chmod 444 "$(ST)/mine/u1/ro.txt"
  chmod 664 "$(ST)/mine/u1/gw.txt"
  printf 'log\n' > "$(ST)/last-smoke.log"
  chmod 444 "$(ST)/last-smoke.log"
}
dead_pid() { # a pid that is certainly not running
  dp_p=$(sh -c 'echo $$')
  printf '%s' "$dp_p"
}
shim_with() { # BODY -> the git shim dir with hook.sh = BODY
  sw_d=$(ul_t_shim_make) || return 1
  printf '%s\n' "$1" > "$sw_d/hook.sh"
  printf '%s' "$sw_d"
}
state_gone() { [ ! -e "$(ST)/staged" ] && [ ! -e "$(ST)/stage.info" ] && [ ! -d "$(WT)" ] && [ ! -e "$(ST)/stage.lock" ]; }
state_kept() { [ -f "$(ST)/staged" ] && [ -f "$(ST)/stage.info" ] && [ -d "$(WT)" ]; }
# stage, then make the "landed staged commit with no record" state: an empty commit lands
# on the branch and `staged` names it
mk_norec() {
  setup || return 1
  stg "$BD/d.tsv"
  cc "a landed commit that carries no update record"
  NR_C=$(cg rev-parse HEAD)
  printf '%s\n' "$NR_C" > "$(ST)/staged"
}

# =================================================================== 0. syntax
ul_t_check "case file passes sh -n" sh -n "$here/cases-review-fixes-5.sh"
ul_t_check "case file passes dash -n" dash_n "$here/cases-review-fixes-5.sh"
ul_t_check "engine passes sh -n" sh -n "$ENG_SRC"
ul_t_check "engine passes dash -n" dash_n "$ENG_SRC"
ul_t_check "common library passes sh -n" sh -n "$COMMON"
ul_t_check "common library passes dash -n" dash_n "$COMMON"

# ======= i. a forced unlock after SIGKILL restores exactly the recorded modes
if can_block; then
  nw || ul_t_done
  ul_t_add_gov_stub "$W_CUST"
  mine_fixture
  m_ro=$(modes "$(ST)/mine/u1/ro.txt"); m_gw=$(modes "$(ST)/mine/u1/gw.txt"); m_d=$(modes "$(ST)/mine/u1"); m_l=$(modes "$(ST)/last-smoke.log")
  KS=$(ul_t_tmp)
  # the shim notes whether the persisted list was already there at the first chmod, does the
  # real chmod -R a-w on the backups, then SIGKILLs the engine (its parent): no trap runs
  printf '#!/bin/sh\ncase "$*" in "-R a-w "*/mine) [ -s "%s/lock-modes" ] || : > "%s/early-miss";; esac\n/bin/chmod "$@"; rc=$?\ncase "$*" in "-R a-w "*/mine) kill -KILL "$PPID";; esac\nexit $rc\n' "$(ST)" "$KS" > "$KS/chmod"
  chmod +x "$KS/chmod"
  run_with_path "$KS" --plan
  ul_t_check "i fixture: the engine really was SIGKILLed mid-lock" ul_t_eq "$RC" 137
  ul_t_check "i fixture: the backups were left read-only and the lock was not released" ul_t_eq "$(test ! -w "$(ST)/mine/u1" && echo ro):$(test -e "$(ST)/stage.lock" && echo lock)" "ro:lock"
  ul_t_check "i: the modes list was persisted under the state directory before the first chmod" ul_t_eq "$(test -s "$(ST)/lock-modes" && echo yes):$(test -e "$KS/early-miss" && echo missing)" "yes:"
  ul_t_run_engine --status
  ul_t_check "i: --status heals the dead lock" ul_t_has "$OUT" '^healed=yes$'
  ul_t_check "i: a deliberately read-only backup stays read-only (no blanket u+w)" ul_t_eq "$(modes "$(ST)/mine/u1/ro.txt")" "$m_ro"
  ul_t_check "i: ... a group-writable backup keeps its modes" ul_t_eq "$(modes "$(ST)/mine/u1/gw.txt")" "$m_gw"
  ul_t_check "i: ... the directory is writable again exactly as it was" ul_t_eq "$(modes "$(ST)/mine/u1")" "$m_d"
  ul_t_check "i: ... a read-only smoke log stays read-only" ul_t_eq "$(modes "$(ST)/last-smoke.log")" "$m_l"
  ul_t_check "i: ... the persisted list is deleted once restored" test ! -e "$(ST)/lock-modes"
  ul_t_check "i: ... and the lock file is gone" test ! -e "$(ST)/stage.lock"
  chmod u+w "$(ST)/last-smoke.log" "$(ST)/mine/u1/ro.txt" "$(ST)/mine/u1/gw.txt" 2>/dev/null

  # a normal run (no kill) leaves no list behind, and the in-process restore is unchanged
  nw || ul_t_done
  ul_t_add_gov_stub "$W_CUST"
  mine_fixture
  m_ro=$(modes "$(ST)/mine/u1/ro.txt"); m_gw=$(modes "$(ST)/mine/u1/gw.txt"); m_d=$(modes "$(ST)/mine/u1")
  pl
  ul_t_check "i: a normal --plan still restores every mode" ul_t_eq "$(modes "$(ST)/mine/u1/ro.txt"):$(modes "$(ST)/mine/u1/gw.txt"):$(modes "$(ST)/mine/u1")" "$m_ro:$m_gw:$m_d"
  ul_t_check "i: ... and leaves no persisted list" test ! -e "$(ST)/lock-modes"
  chmod u+w "$(ST)/last-smoke.log" "$(ST)/mine/u1/ro.txt" "$(ST)/mine/u1/gw.txt" 2>/dev/null

  # a stale list from an earlier kill is restored before a new lock overwrites it
  nw || ul_t_done
  ul_t_add_gov_stub "$W_CUST"
  mine_fixture
  m_ro=$(modes "$(ST)/mine/u1/ro.txt"); m_gw=$(modes "$(ST)/mine/u1/gw.txt"); m_d=$(modes "$(ST)/mine/u1")
  KS=$(ul_t_tmp)
  printf '#!/bin/sh\n/bin/chmod "$@"; rc=$?\ncase "$*" in "-R a-w "*/mine) kill -KILL "$PPID";; esac\nexit $rc\n' > "$KS/chmod"
  chmod +x "$KS/chmod"
  run_with_path "$KS" --plan
  ul_t_check "i fixture: killed once" ul_t_eq "$RC" 137
  pl
  ul_t_check "i: the next plan heals the dead lock and keeps a read-only backup read-only" ul_t_eq "$(modes "$(ST)/mine/u1/ro.txt"):$(modes "$(ST)/mine/u1/gw.txt"):$(modes "$(ST)/mine/u1")" "$m_ro:$m_gw:$m_d"
  ul_t_check "i: ... and the plan ran" ul_t_eq "$(kv result)" planned
  chmod u+w "$(ST)/last-smoke.log" "$(ST)/mine/u1/ro.txt" "$(ST)/mine/u1/gw.txt" 2>/dev/null

  # NO persisted list (a lock left by an older engine): nothing it cannot prove it changed
  # is changed; a read-only tree is reported, not made writable
  nw || ul_t_done
  ul_t_add_gov_stub "$W_CUST"
  mine_fixture
  chmod -R a-w "$(ST)/mine"
  m_ro=$(modes "$(ST)/mine/u1/ro.txt"); m_gw=$(modes "$(ST)/mine/u1/gw.txt"); m_d=$(modes "$(ST)/mine/u1")
  printf '%s\n' "$(dead_pid)" > "$(ST)/stage.lock"
  ul_t_run_engine --status
  ul_t_check "i no-list: the dead lock is healed" ul_t_has "$OUT" '^healed=yes$'
  ul_t_check "i no-list: no mode was changed (no blanket chmod)" ul_t_eq "$(modes "$(ST)/mine/u1/ro.txt"):$(modes "$(ST)/mine/u1/gw.txt"):$(modes "$(ST)/mine/u1")" "$m_ro:$m_gw:$m_d"
  ul_t_check "i no-list: a warning says no permission record exists and nothing was changed" ul_t_has "$OUT" '^warning=.*no permission record'
  chmod -R u+w "$(ST)/mine" 2>/dev/null; chmod u+w "$(ST)/last-smoke.log" 2>/dev/null

  # NO list and nothing read-only: silent
  nw || ul_t_done
  ul_t_add_gov_stub "$W_CUST"
  mkdir -p "$(ST)/mine/u1"; printf 'a\n' > "$(ST)/mine/u1/f.txt"
  printf '%s\n' "$(dead_pid)" > "$(ST)/stage.lock"
  ul_t_run_engine --status
  ul_t_check "i no-list: a dead lock over a writable tree is healed without a warning" ul_t_eq "$(ul_t_has "$OUT" '^healed=yes$' && echo healed):$(ul_t_has "$OUT" '^warning=' && echo warned)" "healed:"
else
  ul_t_check "i: skipped (a read-only file does not stop this user)" true
fi

# ============ ii. a landed staged commit with no record: --finish --no-record
# plain --finish names the way out
mk_norec || ul_t_done
fin
ul_t_check "ii: plain --finish on a landed commit with no record is refused" ul_t_eq "$(test "$RC" = 1 && echo refused)" refused
ul_t_check "ii: ... and the message names --finish --no-record" ul_t_has "$OUT" '--finish --no-record'
ul_t_check "ii: ... the retry state is untouched" state_kept
# the way out
H0=$(cg rev-parse HEAD)
ul_t_run_engine --finish --no-record
ul_t_check "ii: --finish --no-record exits 0" ul_t_eq "$RC" 0
ul_t_check "ii: ... result=cleared-without-record naming the staged commit" ul_t_eq "$(res):$(printf '%s\n' "$OUT" | sed -n 's/^result=cleared-without-record staged=\([0-9a-f]*\).*/\1/p')" "cleared-without-record:$NR_C"
ul_t_check "ii: ... a note says the post-landing checks did NOT run" ul_t_has "$OUT" '^note=.*did NOT run'
ul_t_check "ii: ... and names the checks script to run by hand" ul_t_has "$OUT" '^note=.*sh plugins/loom-maintenance/scripts/updates-checks\.sh'
ul_t_check "ii: ... staged, stage.info, the worktree and the lock are gone" state_gone
ul_t_check "ii: ... HEAD did not move" ul_t_eq "$(cg rev-parse HEAD)" "$H0"
ul_t_check "ii: ... it is not reported as applied" ul_t_hasnt "$OUT" '^result=applied'
fin
ul_t_check "ii: a later --finish has nothing to do" ul_t_has "$OUT" '^result=not-landed'
# the flag may come before the subcommand too
mk_norec || ul_t_done
ul_t_run_engine --no-record --finish
ul_t_check "ii: --no-record before --finish works the same" ul_t_eq "$(res)" cleared-without-record
# HEAD moved past the staged commit: still an ancestor of HEAD
mk_norec || ul_t_done
cc "work after the landing"
ul_t_run_engine --finish --no-record
ul_t_check "ii: a staged commit that is an ancestor of a newer HEAD is cleared too" ul_t_eq "$(res):$(printf '%s\n' "$OUT" | sed -n 's/^result=cleared-without-record staged=\([0-9a-f]*\).*/\1/p')" "cleared-without-record:$NR_C"
ul_t_check "ii: ... and the state is gone" state_gone

# refused: the record is present (a normal landed update)
setup || ul_t_done
stg "$BD/d.tsv"
ul_t_land
ul_t_run_engine --finish --no-record
ul_t_check "ii: with a record present --no-record is refused" ul_t_eq "$RC:$(res)" "1:refused"
ul_t_check "ii: ... the reason says the record is there and the checks should run" ul_t_has "$OUT" '^result=refused reason=.*record'
ul_t_check "ii: ... nothing was cleared" state_kept
fin
ul_t_check "ii: ... and a plain --finish still applies the update" ul_t_has "$OUT" '^result=applied '

# refused: not landed
setup || ul_t_done
stg "$BD/d.tsv"
ul_t_run_engine --finish --no-record
ul_t_check "ii: a staged commit that has not landed: refused" ul_t_eq "$RC:$(res)" "1:refused"
ul_t_check "ii: ... the reason says it has not landed" ul_t_has "$OUT" '^result=refused reason=.*not landed'
ul_t_check "ii: ... nothing was cleared" state_kept

# refused: nothing staged
nw || ul_t_done
ul_t_run_engine --finish --no-record
ul_t_check "ii: nothing staged: refused" ul_t_eq "$RC:$(res)" "1:refused"
ul_t_check "ii: ... the reason says nothing is staged" ul_t_has "$OUT" '^result=refused reason=.*nothing is staged'

# refused: git cannot read the record (a read failure is not "absent")
mk_norec || ul_t_done
SHIM=$(shim_with 'case " $* " in *" --diff-filter=A "*) echo "fatal: shim" >&2; exit 128;; esac')
ul_t_run_engine_shim "$SHIM" --finish --no-record
ul_t_check "ii: a record-read failure refuses --no-record" ul_t_eq "$RC:$(res)" "1:refused"
ul_t_check "ii: ... saying git could not read it" ul_t_has "$OUT" '^result=refused reason=.*could not read'
ul_t_check "ii: ... the retry state is kept" state_kept
ul_t_run_engine --finish --no-record
ul_t_check "ii: ... and the retry with a working git clears it" ul_t_eq "$(res)" cleared-without-record

# the record-read-failed message names the flag where it applies
setup || ul_t_done
stg "$BD/d.tsv"
ul_t_land
SHIM=$(shim_with 'case " $* " in *" show "*.applied*) echo "fatal: shim" >&2; exit 128;; esac')
ul_t_run_engine_shim "$SHIM" --finish
ul_t_check "ii: result=record-read-failed names --finish --no-record in its note" ul_t_eq "$(res):$(printf '%s\n' "$OUT" | grep -c -- '^note=.*--finish --no-record')" "record-read-failed:1"

# --no-record goes with --finish only
nw || ul_t_done
for nr_c in --status --plan --abandon --detect-base; do
  ul_t_run_engine "$nr_c" --no-record
  ul_t_check "ii: $nr_c --no-record is a usage error" ul_t_eq "$RC:$(printf '%s\n' "$OUT" | grep -c '^error --no-record')" "2:1"
done
ul_t_run_engine --undo --no-record
ul_t_check "ii: --undo --no-record is a usage error" ul_t_eq "$RC" 2
ul_t_run_engine --stage "$BD/none.tsv" --no-record
ul_t_check "ii: --stage --no-record is a usage error" ul_t_eq "$RC" 2
ul_t_run_engine --help
ul_t_check "ii: the usage text lists --finish --no-record" ul_t_has "$OUT" '--no-record'

# docs: the contract header and the skill say when to use it
ul_t_check "ii: the contract header documents --finish --no-record" grep -qF -- '--finish --no-record' "$COMMON"
ul_t_check "ii: the contract header documents the persisted lock-modes list" grep -qF 'lock-modes' "$COMMON"
ul_t_check "ii: the skill's Step 9 offers --no-record only after the user agrees" grep -qF -- '--finish --no-record' "$SKILL"
ul_t_check "ii: ... and says the checks did not run" grep -q 'did NOT run' "$SKILL"

# ================= iii. an orphan stage.info (no staged, no worktree) is removed
nw || ul_t_done
mkdir -p "$(ST)"
printf 'tag=loom/pre-update-x\nupdate_id=u\n' > "$(ST)/stage.info"
ul_t_run_engine --abandon
ul_t_check "iii: --abandon with only a stage.info: nothing-staged" ul_t_eq "$(kv result)" nothing-staged
ul_t_check "iii: ... it reports cleaned=stage.info" ul_t_eq "$(kv cleaned)" stage.info
ul_t_check "iii: ... and the orphan is gone" test ! -e "$(ST)/stage.info"
ul_t_run_engine --abandon
ul_t_check "iii: a second --abandon has nothing to clean" ul_t_eq "$(kv result):$(kv cleaned)" "nothing-staged:"

# --status heals it too
printf 'tag=loom/pre-update-x\n' > "$(ST)/stage.info"
ul_t_run_engine --status
ul_t_check "iii: --status removes the orphan" test ! -e "$(ST)/stage.info"
ul_t_check "iii: ... and reports the heal" ul_t_has "$OUT" '^healed=yes$'

# a lost staged marker with the worktree still there: the worktree goes, then the orphan
setup || ul_t_done
stg "$BD/d.tsv"
rm -f "$(ST)/staged"
ul_t_run_engine --abandon
ul_t_check "iii: staged lost, worktree and stage.info left: both cleaned" ul_t_eq "$(kv result):$(kv cleaned):$(test -e "$(ST)/stage.info" && echo info):$(test -d "$(WT)" && echo wt)" "nothing-staged:stage.info::"

# a stage.info that belongs to a staged update is NOT an orphan
setup || ul_t_done
stg "$BD/d.tsv"
ul_t_run_engine --status
ul_t_check "iii: stage.info beside a staged marker is kept" state_kept
ul_t_run_engine --abandon
ul_t_check "iii: ... and --abandon of a real staged update is unchanged" ul_t_has "$OUT" '^result=abandoned '

# ======== iv. a snoozed note's repeat decline writes no new ledger row
# helpers: rows of the ledger at HEAD for one id, and a decisions file from notes.tsv
rows_of() { show HEAD $LEDGER | awk -F'\t' -v i="$1" '$1 == i' | wc -l | tr -d ' '; }
lastrow() { show HEAD $LEDGER | awk -F'\t' -v i="$1" '$1 == i { r = $2 "/" $3 } END { print r }'; }
gen_dec() { # FILE [ID=OUTCOME...] : every offered note declined (a safety note applied) unless overridden
  gd_f=$1; shift
  : > "$gd_f"
  while IFS="$TAB" read -r gd_id gd_r gd_sf gd_rest; do
    gd_o=decline
    [ "$gd_sf" = true ] && gd_o=apply
    for gd_a in "$@"; do
      case $gd_a in "$gd_id="*) gd_o=${gd_a#*=};; esac
    done
    printf 'note:%s\t%s\n' "$gd_id" "$gd_o" >> "$gd_f"
  done < "$(ST)/notes.tsv"
  if grep -q '_unnoted' "$(ST)/groups.tsv"; then printf 'note:_unnoted\tapply\n' >> "$gd_f"; fi
  awk -F'\t' '$3 == "hold" { print $1 "\thold" }' "$(ST)/plan.tsv" >> "$gd_f"
}
nblob() { ug rev-parse "HEAD:$NOTES/$1.md"; }
upstream_move() { # N : an upstream commit that touches no note
  ul_t_edit "$W_UP" ".docs/guides/EXTRA-$1.md" "extra guide $1" "upstream: extra guide $1" >/dev/null
}
update_again() { # LABEL [ID=OUTCOME...] : move upstream, plan, decide, stage, land, finish
  ua_l=$1; shift
  UA_N=$((${UA_N:-0} + 1))
  upstream_move "$UA_N"
  pl
  ul_t_check "$ua_l: the plan ran" ul_t_eq "$(kv result)" planned
  gen_dec "$BD/ua.tsv" "$@"
  stg "$BD/ua.tsv"
  ul_t_check "$ua_l: staged" ul_t_eq "$(kv result)" staged
  ul_t_check "$ua_l: landed" ul_t_land
  fin
  ul_t_check "$ua_l: applied" ul_t_has "$OUT" '^result=applied '
}

nw || ul_t_done
ul_t_add_gov_stub "$W_CUST"
pl
ul_t_settings_variant good "$BD/good.json"
asv $SET "$BD/good.json" $HOOKS,$SETASK
ul_t_decisions "$BD/d1.tsv" \
  "$SET${TAB}adapted" "$AMD${TAB}hold" \
  "note:$HOOKS${TAB}apply" "note:$SETASK${TAB}apply" "note:$GUIDE${TAB}decline" \
  "note:$FOLLOW${TAB}decline" "note:$LADDER${TAB}apply" "note:_unnoted${TAB}apply"
stg "$BD/d1.tsv"
ul_t_check "iv fixture: the first update (the decline) staged" ul_t_eq "$(kv result)" staged
ul_t_check "iv fixture: ... landed" ul_t_land
fin
ul_t_check "iv fixture: ... and applied" ul_t_has "$OUT" '^result=applied '
G1=$(rows_of $GUIDE); F1=$(rows_of $FOLLOW)
ul_t_check "iv fixture: the first decline wrote one declined row for the guidance note" ul_t_eq "$G1:$(lastrow $GUIDE | cut -d/ -f1)" "1:declined"

# same blob, declined again: no new rows
update_again "iv repeat"
ul_t_check "iv: a repeat decline of the same text writes no new row (guidance)" ul_t_eq "$(rows_of $GUIDE)" "$G1"
ul_t_check "iv: ... nor for the follow-up note" ul_t_eq "$(rows_of $FOLLOW)" "$F1"
pl
ul_t_check "iv: the ledger is still read correctly: the note is still snoozed (latest row wins)" ul_t_eq "$(NC $GUIDE 12):$(NC $GUIDE 6)" "yes:yes"
update_again "iv repeat2"
ul_t_check "iv: a second repeat still writes none" ul_t_eq "$(rows_of $GUIDE):$(rows_of $FOLLOW)" "$G1:$F1"

# a changed note text is a different blob: a row is written
printf '\nA later edit to the guidance note text.\n' >> "$W_UP/$NOTES/$GUIDE.md"
ul_t_commit "$W_UP" "edit the guidance note" >/dev/null
NB=$(nblob $GUIDE)
update_again "iv blob"
ul_t_check "iv: a different note blob still writes a declined row" ul_t_eq "$(rows_of $GUIDE):$(lastrow $GUIDE)" "$((G1 + 1)):declined/$NB"

# a different outcome is a row too
G2=$(rows_of $GUIDE)
LEDGER_BEFORE=$(show HEAD $LEDGER)
update_again "iv outcome" "$GUIDE=acknowledge"
ul_t_check "iv: a different outcome (acknowledged after declined) writes a row" ul_t_eq "$(rows_of $GUIDE):$(lastrow $GUIDE | cut -d/ -f1)" "$((G2 + 1)):acknowledged"

# undo still restores the ledger exactly
und
ul_t_check "iv: --undo of that update succeeds" ul_t_has "$OUT" '^result=undone '
ul_t_check "iv: ... and the ledger is back to what it was before that update" ul_t_eq "$(show HEAD $LEDGER)" "$LEDGER_BEFORE"

# ===== v. review follow-ups
# --no-record names the tag and says --undo cannot reach this update
mk_norec || ul_t_done
V_TAG=$(sed -n 's/^tag=//p' "$(ST)/stage.info" | head -1)
ul_t_run_engine --finish --no-record
ul_t_check "v: --no-record prints the pre-update tag beside the staged sha" ul_t_eq "$(printf '%s\n' "$OUT" | sed -n 's/^result=cleared-without-record staged=[0-9a-f]* tag=//p')" "$V_TAG"
ul_t_check "v: ... the tag is a real value, not empty" ne "$V_TAG" ""
ul_t_check "v: ... the note says --undo will not find this update" ul_t_has "$OUT" '^note=.*--undo.*not'
ul_t_check "v: ... and names git revert as the way back" ul_t_has "$OUT" '^note=.*git revert'
ul_t_check "v: ... and still says the checks did NOT run" ul_t_has "$OUT" '^note=.*did NOT run'
# stage.info already gone: still clears, tag unknown
mk_norec || ul_t_done
rm -f "$(ST)/stage.info"
ul_t_run_engine --finish --no-record
ul_t_check "v: with stage.info missing --no-record succeeds with tag=unknown" ul_t_eq "$RC:$(printf '%s\n' "$OUT" | sed -n 's/^result=cleared-without-record staged=[0-9a-f]* tag=//p')" "0:unknown"
# staged holding something that is not a sha: refused, nothing cleared
mk_norec || ul_t_done
printf 'not-a-sha\n' > "$(ST)/staged"
ul_t_run_engine --finish --no-record
ul_t_check "v: a staged marker that is not a commit is refused" ul_t_eq "$RC:$(res)" "1:refused"
ul_t_check "v: ... and the state is kept" state_kept

# docs: the header and the skill say --undo cannot reach it, and when the flag is needed
ul_t_check "v: the contract header says --undo cannot reach a --no-record update" grep -qF 'cannot reach' "$COMMON"
ul_t_check "v: the skill relays the tag for a --no-record clear" grep -qF 'cleared-without-record' "$SKILL"

# a lock-modes list line must be three w/- characters and a path under the state directory
if can_block; then
  nw || ul_t_done
  ul_t_add_gov_stub "$W_CUST"
  mkdir -p "$(ST)/mine/u1"
  printf 'a\n' > "$(ST)/mine/u1/ok.txt";  chmod 444 "$(ST)/mine/u1/ok.txt"
  printf 'b\n' > "$(ST)/mine/u1/bad.txt"; chmod 664 "$(ST)/mine/u1/bad.txt"
  printf 'c\n' > "$(ST)/mine/u1/bare.txt"; chmod 664 "$(ST)/mine/u1/bare.txt"
  OUTSIDE=$(ul_t_tmp); printf 'o\n' > "$OUTSIDE/f.txt"; chmod 664 "$OUTSIDE/f.txt"
  printf 'w-- %s\n' "$(ST)/mine/u1/ok.txt" > "$(ST)/lock-modes"
  printf 'xyz %s\n' "$(ST)/mine/u1/bad.txt" >> "$(ST)/lock-modes"
  printf '%s\n' "$(ST)/mine/u1/bare.txt" >> "$(ST)/lock-modes"
  printf -- '--- %s\n' "$OUTSIDE/f.txt" >> "$(ST)/lock-modes"
  printf '%s\n' "$(dead_pid)" > "$(ST)/stage.lock"
  ul_t_run_engine --status
  ul_t_check "v lock-modes: a well-formed line under the state directory is still restored" ul_t_eq "$(modes "$(ST)/mine/u1/ok.txt")" "-rw-r--r--"
  ul_t_check "v lock-modes: a malformed first field changes nothing" ul_t_eq "$(modes "$(ST)/mine/u1/bad.txt")" "-rw-rw-r--"
  ul_t_check "v lock-modes: a bare path (no mode field) changes nothing" ul_t_eq "$(modes "$(ST)/mine/u1/bare.txt")" "-rw-rw-r--"
  ul_t_check "v lock-modes: a path outside the state directory changes nothing" ul_t_eq "$(modes "$OUTSIDE/f.txt")" "-rw-rw-r--"
  ul_t_check "v lock-modes: each skipped line is reported as a warning" ul_t_eq "$(printf '%s\n' "$OUT" | grep -c '^warning=.*lock-modes')" 3
else
  ul_t_check "v lock-modes: skipped (a read-only file does not stop this user)" true
fi

# a decline whose note blob could not be read (`-`) is not proven the same: it writes its row
# (git is shimmed to fail hashing one note, which is how a blob comes out as `-`)
nw || ul_t_done
ul_t_add_gov_stub "$W_CUST"
pl
ul_t_settings_variant good "$BD/good.json"
asv $SET "$BD/good.json" $HOOKS,$SETASK
unreadable_update() { # LABEL [DECISIONS] : one more update with the guidance note unhashable at staging
  uu_l=$1
  if [ -n "${2:-}" ]; then
    cp "$2" "$BD/uu.tsv"   # the first update goes on the plan and saved settings already made
  else
    UA_N=$((${UA_N:-0} + 100))
    upstream_move "$UA_N"
    pl
    gen_dec "$BD/uu.tsv"
  fi
  # git cannot hash that one note's text, so its ledger blob is `-`
  uu_s=$(shim_with 'case " $* " in *" hash-object "*'"$GUIDE"'.md*) exit 128;; esac')
  ul_t_run_engine_shim "$uu_s" --stage "$BD/uu.tsv"
  ul_t_check "$uu_l: staged" ul_t_eq "$(kv result)" staged
  ul_t_check "$uu_l: landed" ul_t_land
  fin
  ul_t_check "$uu_l: applied" ul_t_has "$OUT" '^result=applied '
}
ul_t_decisions "$BD/dv.tsv" \
  "$SET${TAB}adapted" "$AMD${TAB}hold" \
  "note:$HOOKS${TAB}apply" "note:$SETASK${TAB}apply" "note:$GUIDE${TAB}decline" \
  "note:$FOLLOW${TAB}decline" "note:$LADDER${TAB}apply" "note:_unnoted${TAB}apply"
unreadable_update "v blob-1" "$BD/dv.tsv"
V1=$(rows_of $GUIDE)
ul_t_check "v: an unreadable note blob is recorded as - on its declined row" ul_t_eq "$(lastrow $GUIDE)" "declined/-"
unreadable_update "v blob-2"
ul_t_check "v: a repeat decline with blob - still writes a row" ul_t_eq "$(rows_of $GUIDE)" "$((V1 + 1))"
update_again "v real"
V2=$(rows_of $GUIDE)
ul_t_check "v: a real blob after a - row writes its row" ul_t_eq "$V2:$(lastrow $GUIDE)" "$((V1 + 2)):declined/$(nblob $GUIDE)"
update_again "v real2"
ul_t_check "v: ... and the same real blob again still skips" ul_t_eq "$(rows_of $GUIDE)" "$V2"

ul_t_done
