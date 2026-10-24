#!/bin/sh
# Cases for LOOM-0075, the four engine edge cases carried out of Phase 0 (each
# case below failed against the engine before its fix):
#   a  a kill (INT/TERM) that lands inside cg_lock's chmod must not leave state/mine
#      read-only: the "locked" marker is set BEFORE the first chmod, and a mode that
#      cannot be recorded or restored is reported, never swallowed
#   b  a partial marker deletion in --finish must leave a state a retry can use:
#      stage.info goes first, `staged` (the authority) last, and the cleanup line
#      says exactly what remains
#   c  a landed --finish whose record read failed (even only the tag) is
#      result=record-read-failed with the retry state kept, never result=applied
#      with an empty tag
#   d  the early-exit trap must not run an unrelated executable named cg_unlock
#      that happens to be on PATH
# POSIX sh. Prints PASS/FAIL lines; exit status is the overall result.
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$here/lib.sh"

ENG_SRC=$UL_T_ENGDIR/update-loom.sh
TAB=$(printf '\t')

kv() { printf '%s\n' "$OUT" | sed -n "s/^$1=//p" | head -1; }
dash_n() { [ -x /bin/dash ] || return 0; /bin/dash -n "$1"; }
ne() { [ "$1" != "$2" ]; }
cg() { git -C "$W_CUST" "$@"; }
nw() {
  nw_d=$(ul_t_tmp) || return 1
  ul_t_world "$nw_d" || { echo "FAIL  fixture world could not be built"; fail=1; return 1; }
}
ST() { ul_t_state; }
pl() { ul_t_run_engine --plan; }
asv() { ul_t_run_engine --adapt-save "$1" "$2" "$3"; }
stg() { ul_t_run_engine --stage "$1"; }
fin() { ul_t_run_engine --finish; }

SET=.claude/settings.json
AMD=.logic-loom/memory/amendments.md
HOOKS=hooks-guard-dangerous
SETASK=settings-ask-restore
GUIDE=fixture-doc-guidance
FOLLOW=fixture-doc-followup
LADDER=amendments-ladder-plus-three
BD=$(ul_t_tmp)

mkdec() { # FILE
  ul_t_decisions "$1" \
    "$SET${TAB}adapted" "$AMD${TAB}hold" \
    "note:$HOOKS${TAB}apply" "note:$SETASK${TAB}apply" "note:$GUIDE${TAB}apply" \
    "note:$FOLLOW${TAB}apply" "note:$LADDER${TAB}apply" "note:_unnoted${TAB}apply"
}
setup() { # a world with the governance stub, planned, good settings saved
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
shim_with() { # BODY -> the git shim dir with hook.sh = BODY
  sw_d=$(ul_t_shim_make) || return 1
  printf '%s\n' "$1" > "$sw_d/hook.sh"
  printf '%s' "$sw_d"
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

# =================================================================== 0. syntax
ul_t_check "case file passes sh -n" sh -n "$here/cases-review-fixes-4.sh"
ul_t_check "case file passes dash -n" dash_n "$here/cases-review-fixes-4.sh"
ul_t_check "engine passes sh -n" sh -n "$ENG_SRC"
ul_t_check "engine passes dash -n" dash_n "$ENG_SRC"

# ============================== a. a kill inside cg_lock's chmod leaves state/mine writable
if can_block; then
  nw || ul_t_done
  ul_t_add_gov_stub "$W_CUST"
  mine_fixture
  m_ro=$(modes "$(ST)/mine/u1/ro.txt"); m_gw=$(modes "$(ST)/mine/u1/gw.txt"); m_d=$(modes "$(ST)/mine/u1"); m_l=$(modes "$(ST)/last-smoke.log")
  KS=$(ul_t_tmp)
  # the shim does the real chmod -R a-w on the backups, then TERMs the engine (its parent):
  # the signal lands exactly inside the lock, before the old code had marked it held
  printf '#!/bin/sh\n/bin/chmod "$@"; rc=$?\ncase "$*" in "-R a-w "*/mine) kill -TERM "$PPID";; esac\nexit $rc\n' > "$KS/chmod"
  chmod +x "$KS/chmod"
  run_with_path "$KS" --plan
  ul_t_check "a fixture: the engine really was terminated mid-lock" ul_t_eq "$RC" 143
  ul_t_check "a: the backup directory is writable again after the kill" test -w "$(ST)/mine/u1"
  ul_t_check "a: ... a read-only backup keeps its original modes" ul_t_eq "$(modes "$(ST)/mine/u1/ro.txt")" "$m_ro"
  ul_t_check "a: ... a group-writable backup keeps its original modes" ul_t_eq "$(modes "$(ST)/mine/u1/gw.txt")" "$m_gw"
  ul_t_check "a: ... the directory keeps its original modes" ul_t_eq "$(modes "$(ST)/mine/u1")" "$m_d"
  ul_t_check "a: ... a read-only smoke log stays read-only" ul_t_eq "$(modes "$(ST)/last-smoke.log")" "$m_l"
  ul_t_check "a: ... and the lock file is gone" test ! -e "$(ST)/stage.lock"
  chmod u+w "$(ST)/last-smoke.log" "$(ST)/mine/u1/ro.txt" "$(ST)/mine/u1/gw.txt" 2>/dev/null

  # a mode that cannot be RECORDED is reported, and that tree is not locked
  nw || ul_t_done
  ul_t_add_gov_stub "$W_CUST"
  mine_fixture
  m_gw=$(modes "$(ST)/mine/u1/gw.txt"); m_d=$(modes "$(ST)/mine/u1")
  KS=$(ul_t_tmp)
  printf '#!/bin/sh\ncase "$*" in *"/mine/"*|*/mine) echo "ls: shim: cannot stat" >&2; exit 1;; esac\nexec /bin/ls "$@"\n' > "$KS/ls"
  chmod +x "$KS/ls"
  run_with_path "$KS" --plan
  ul_t_check "a fixture: the plan still ran" ul_t_has "$OUT" '^result=planned$'
  ul_t_check "a: a mode that cannot be recorded is reported, not ignored" ul_t_has "$OUT" '^warning=read-only lock skipped for .*mine'
  ul_t_check "a: ... the backups keep every mode (nothing was locked blind)" ul_t_eq "$(modes "$(ST)/mine/u1/gw.txt"):$(modes "$(ST)/mine/u1")" "$m_gw:$m_d"
  chmod u+w "$(ST)/last-smoke.log" "$(ST)/mine/u1/ro.txt" 2>/dev/null

  # a mode that cannot be RESTORED is reported
  nw || ul_t_done
  ul_t_add_gov_stub "$W_CUST"
  mine_fixture
  KS=$(ul_t_tmp)
  printf '#!/bin/sh\ncase "$*" in *gw.txt) echo "chmod: shim: Operation not permitted" >&2; exit 1;; esac\nexec /bin/chmod "$@"\n' > "$KS/chmod"
  chmod +x "$KS/chmod"
  run_with_path "$KS" --plan
  ul_t_check "a fixture: the plan still ran when a restore failed" ul_t_has "$OUT" '^result=planned$'
  ul_t_check "a: a mode that cannot be restored is reported, naming the path" ul_t_has "$OUT" '^warning=could not restore the permissions of .*gw\.txt'
  chmod u+w "$(ST)/last-smoke.log" "$(ST)/mine/u1/ro.txt" "$(ST)/mine/u1/gw.txt" 2>/dev/null
else
  ul_t_check "a: skipped (a read-only file does not stop this user)" true
fi

# ================ b. a partial marker deletion leaves a state a retry can use
if can_block; then
  # stage.info is something rm -f cannot remove (a non-empty directory); staged can be
  setup || ul_t_done
  stg "$BD/d.tsv"
  S=$(kv staged)
  ul_t_land
  rm -f "$(ST)/stage.info"
  mkdir -p "$(ST)/stage.info/inner"
  : > "$(ST)/stage.info/inner/x"
  fin
  ul_t_check "b fixture: the update was applied" ul_t_has "$OUT" '^result=applied '
  ul_t_check "b: ... with cleanup=incomplete and exit 1" ul_t_eq "$(printf '%s\n' "$OUT" | grep -c '^cleanup=incomplete reason=.'):$RC" "1:1"
  ul_t_check "b: ... and staged is still there (it goes last, so the state still describes itself)" test -f "$(ST)/staged"
  ul_t_check "b: ... the line names what is kept" ul_t_has "$OUT" '^cleanup=incomplete reason=.*; staged and stage.info are kept, so run'
  rm -rf "$(ST)/stage.info"
  fin
  ul_t_check "b: the retry once the cause is gone finishes" ul_t_has "$OUT" '^result=applied '
  ul_t_check "b: ... and the markers are now gone" ul_t_eq "$(test -e "$(ST)/staged" && echo staged; test -e "$(ST)/stage.info" && echo info)" ""
  ul_t_check "b: ... exit 0" ul_t_eq "$RC" 0

  # the other way round: staged cannot be removed, stage.info can. The report must say
  # staged alone is kept, and the retry must work
  setup || ul_t_done
  stg "$BD/d.tsv"
  ul_t_land
  SHIM=$(ul_t_shim_make)
  printf '#!/bin/sh\nfor a in "$@"; do case $a in */staged) echo "rm: shim: cannot remove" >&2; exit 1;; esac; done\nexec /bin/rm "$@"\n' > "$SHIM/rm"
  chmod +x "$SHIM/rm"
  run_with_path "$SHIM" --finish
  ul_t_check "b: staged unremovable: the primary result is kept" ul_t_has "$OUT" '^result=applied '
  ul_t_check "b: ... staged is the marker that remains" ul_t_eq "$(test -f "$(ST)/staged" && echo staged):$(test -e "$(ST)/stage.info" && echo info)" "staged:"
  ul_t_check "b: ... and the line says exactly that (staged alone)" ul_t_has "$OUT" '^cleanup=incomplete reason=.*; staged is kept, so run'
  ul_t_check "b: ... it does not claim stage.info is kept" ul_t_hasnt "$OUT" 'stage.info are kept'
  fin
  ul_t_check "b: the retry works" ul_t_has "$OUT" '^result=applied '
  ul_t_check "b: ... and the markers are gone" ul_t_eq "$(test -e "$(ST)/staged" && echo staged; test -e "$(ST)/stage.info" && echo info)" ""
else
  ul_t_check "b: skipped (a read-only file does not stop this user)" true
fi

# ===== c. a landed --finish with a record-read failure (the tag alone) keeps the retry state
setup || ul_t_done
stg "$BD/d.tsv"
ul_t_land
CNT=$(ul_t_tmp)/count
# the record is read three times (update_id, tag, upstream); the second read fails
SHIM=$(shim_with "case \" \$* \" in *\" show \"*.applied*) n=\$(cat '$CNT' 2>/dev/null || echo 0); n=\$((n + 1)); echo \$n > '$CNT'; if [ \"\$n\" = 2 ]; then echo 'fatal: shim' >&2; exit 128; fi;; esac")
ul_t_run_engine_shim "$SHIM" --finish
ul_t_check "c fixture: the failing read was really the second one" ul_t_eq "$(cat "$CNT" 2>/dev/null)" 3
ul_t_check "c: a tag-only read failure is not result=applied" ul_t_hasnt "$OUT" '^result=applied'
ul_t_check "c: ... it is result=record-read-failed" ul_t_has "$OUT" '^result=record-read-failed '
ul_t_check "c: ... exit non-zero" ne "$RC" 0
ul_t_check "c: ... staged and stage.info are kept" test -f "$(ST)/staged" -a -f "$(ST)/stage.info"
ul_t_check "c: ... the worktree is kept too (nothing was cleared)" test -d "$(ST)/wt"
ul_t_check "c: ... and the lock is released" test ! -e "$(ST)/stage.lock"
fin
ul_t_check "c: the retry with a working git applies" ul_t_has "$OUT" '^result=applied '
ul_t_check "c: ... with the real tag, not an empty one" ul_t_has "$OUT" '^result=applied commit=[0-9a-f]* tag=loom/pre-update-'
ul_t_check "c: ... and the markers are now gone" ul_t_eq "$(test -e "$(ST)/staged" && echo staged; test -e "$(ST)/stage.info" && echo info)" ""

# the first read failing outright (git show) on a landed finish keeps the state as well
setup || ul_t_done
stg "$BD/d.tsv"
ul_t_land
SHIM=$(shim_with 'case " $* " in *" show "*.applied*) echo "fatal: shim" >&2; exit 128;; esac')
ul_t_run_engine_shim "$SHIM" --finish
ul_t_check "c: every record read failing is record-read-failed too" ul_t_has "$OUT" '^result=record-read-failed '
ul_t_check "c: ... and keeps the retry state" test -f "$(ST)/staged" -a -f "$(ST)/stage.info"

# ====== d. the early-exit trap does not run an unrelated cg_unlock found on PATH
nw || ul_t_done
DX=$(ul_t_tmp)
printf '#!/bin/sh\n: > "%s/ran"\n' "$DX" > "$DX/cg_unlock"
chmod +x "$DX/cg_unlock"
run_with_path "$DX" --no-such-subcommand
ul_t_check "d fixture: the usage error exits non-zero" ne "$RC" 0
ul_t_check "d: an executable named cg_unlock on PATH is not run by the exit trap" test ! -e "$DX/ran"
rm -f "$DX/ran"
run_with_path "$DX" --undo a b
ul_t_check "d: ... nor on an argument error" test ! -e "$DX/ran"
rm -f "$DX/ran"
run_with_path "$DX" --help
ul_t_check "d: ... nor on --help" test ! -e "$DX/ran"
rm -f "$DX/ran"
run_with_path "$DX" --status
ul_t_check "d: ... and a normal run still uses the engine's own function, not the PATH one" test ! -e "$DX/ran"
ul_t_check "d: ... and prints no 'not found'" ul_t_hasnt "$OUT" 'not found'
# the flag is the engine's own variable: one exported by the caller cannot pretend cg_unlock exists
OUT=$(cd "$W_CUST" && CG_UNLOCK_DEFINED=1 CG_READY=1 "$SH" "$ENGINE" --no-such-subcommand </dev/null 2>&1)
ul_t_check "d: a caller-exported flag does not make an early exit call a missing function" ul_t_hasnt "$OUT" 'not found'

ul_t_done
