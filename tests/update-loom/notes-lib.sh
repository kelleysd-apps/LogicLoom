#!/bin/sh
# notes-lib.sh -- the "prove every check both ways" machinery behind
# tests/contract/test_update_notes.sh. POSIX sh, SOURCED (never run) with lib.sh
# already sourced (it supplies ROOT-relative helpers, SH and ul_t_tmp).
#
# Runner: un_run NOTES_DIR FIXTURES_DIR GOOD_OVERLAY_OR_EMPTY LINT_FLAGS
# prints one line per finding and a last line `runner pass=<p> fail=<f>`:
#   ok  <id> <what>        BAD <id> <what>: <why>
# It never exits the caller; the caller reads the last line. Trees come from
# un_build_trees (run once, reused): TPL (a copy of this repo's working tree),
# SAN (TPL after sanitize -> strip -> scrub), ADO (SAN filtered by the include/
# exclude/rename rows of packaging/adopt/payload-manifest.txt, plus the merge
# targets copied whole).

UN_ROOT=$UL_T_ROOT
UN_TOOLS=$UN_ROOT/plugins/loom-maintenance/scripts
UN_TPL=
UN_SAN=
UN_ADO=
UN_PASS=0
UN_FAIL=0

un_say() { # KIND ID TEXT
  case $1 in ok) UN_PASS=$((UN_PASS + 1));; *) UN_FAIL=$((UN_FAIL + 1));; esac
  printf '%s %s %s\n' "$1" "$2" "$3"
}

# ------------------------------------------------------------------ the trees
un_copy_tree() { # LISTFILE DEST : copy the listed files of UN_ROOT into DEST
  mkdir -p "$2" || return 1
  tar -C "$UN_ROOT" -T "$1" -cf - | tar -x -C "$2"
}

un_adopted_tree() { # SRC DEST : the adopt payload, built from the manifest rows
  ua_src=$1; ua_dst=$2
  ua_man=$UN_ROOT/packaging/adopt/payload-manifest.txt
  [ -f "$ua_man" ] || return 1
  ua_inc=$(sed -n 's/^include:[[:space:]]*//p' "$ua_man" | sed 's|/*[[:space:]]*$||')
  ua_exc=$(sed -n 's/^exclude:[[:space:]]*//p' "$ua_man" | sed 's|/*[[:space:]]*$||')
  ua_ren=$(sed -n 's/^rename:[[:space:]]*//p' "$ua_man")
  ua_mrg=$(sed -n 's/^merge:[[:space:]]*\([^[:space:]]*\).*/\1/p' "$ua_man")
  ua_all=$(ul_t_tmp)/all.lst
  ( cd "$ua_src" && find . -path ./.git -prune -o -type f -print -o -type l -print ) | sed 's|^\./||' > "$ua_all"
  ua_keep=$(dirname "$ua_all")/keep.lst
  : > "$ua_keep"
  set -f
  ua_oldifs=$IFS
  IFS='
'
  while IFS= read -r ua_f; do
    ua_hit=0
    for ua_p in $ua_inc $ua_mrg; do
      case $ua_f in $ua_p|$ua_p/*) ua_hit=1; break;; esac
    done
    [ "$ua_hit" = 1 ] || continue
    for ua_p in $ua_exc; do
      case $ua_f in $ua_p|$ua_p/*) ua_hit=0; break;; esac
    done
    [ "$ua_hit" = 1 ] && printf '%s\n' "$ua_f" >> "$ua_keep"
  done < "$ua_all"
  mkdir -p "$ua_dst"
  tar -C "$ua_src" -T "$ua_keep" -cf - | tar -x -C "$ua_dst" || { IFS=$ua_oldifs; set +f; return 1; }
  printf '%s\n' "$ua_ren" | while IFS= read -r ua_row; do
    [ -n "$ua_row" ] || continue
    ua_from=${ua_row%% ::*}
    ua_to=${ua_row##*:: }
    if [ -f "$ua_src/$ua_from" ]; then
      mkdir -p "$ua_dst/$(dirname "$ua_to")"
      cp -p "$ua_src/$ua_from" "$ua_dst/$ua_to"
    fi
  done
  IFS=$ua_oldifs
  set +f
  return 0
}

un_build_trees() { # builds UN_TPL UN_SAN UN_ADO once
  [ -n "$UN_TPL" ] && return 0
  ub_w=$(ul_t_tmp) || return 1
  ub_list=$ub_w/files.lst
  ( cd "$UN_ROOT" && git ls-files --cached --others --exclude-standard ) | while IFS= read -r ub_f; do
    if [ -e "$UN_ROOT/$ub_f" ] || [ -L "$UN_ROOT/$ub_f" ]; then printf '%s\n' "$ub_f"; fi
  done > "$ub_list"
  un_copy_tree "$ub_list" "$ub_w/template" || return 1
  cp -Rp "$ub_w/template" "$ub_w/sanitized" || return 1
  ( cd "$ub_w/sanitized" \
    && git init -q \
    && git add -A \
    && bash .logic-loom/scripts/bash/sanitize-for-template.sh \
    && bash .logic-loom/scripts/bash/strip-harness-dev.sh \
    && LOOM_SCRUB_ROOT="$ub_w/sanitized" bash "$UN_ROOT/.logic-loom/scripts/bash/history-scrub.sh" ) \
    > "$ub_w/sanitize.log" 2>&1 || { tail -5 "$ub_w/sanitize.log" >&2; return 1; }
  un_adopted_tree "$ub_w/sanitized" "$ub_w/adopted" || return 1
  UN_TPL=$ub_w/template; UN_SAN=$ub_w/sanitized; UN_ADO=$ub_w/adopted
}

# Copy a good overlay (a tree/ directory) over every positive tree and the defect base.
un_overlay_all() { # OVERLAYDIR
  for uo_t in "$UN_TPL" "$UN_SAN" "$UN_ADO"; do cp -Rp "$1/." "$uo_t/" || return 1; done
}

# ------------------------------------------------------------- running a check
UN_RC=0
UN_LAST=
un_exec() { # TREE CHECKFILE : runs per the check contract; sets UN_RC, UN_LAST
  ue_out=$(cd "$1" && REPO_ROOT=$1 UPDATE_TOOLS=$UN_TOOLS "$SH" "$2" 2>/dev/null)
  UN_RC=$?
  UN_LAST=$(printf '%s\n' "$ue_out" | tail -n 1)
}

# Overlay DEFECTDIR/tree onto UN_TPL (and delete the paths listed in DEFECTDIR/delete),
# run the check, put every touched file back exactly as it was.
un_exec_defect() { # DEFECTDIR CHECKFILE : base tree = DEFECTDIR/base (template|sanitized|adopted), default template
  ud_tree=$UN_TPL
  if [ -f "$1/base" ]; then
    ud_b=$(sed -n '1p' "$1/base" | tr -d ' \t\r')
    case $ud_b in
      template) ud_tree=$UN_TPL;;
      sanitized) ud_tree=$UN_SAN;;
      adopted) ud_tree=$UN_ADO;;
      *) UN_RC=99; UN_LAST="bad base tree name in $1/base: $ud_b"; return 0;;
    esac
  fi
  ud_bk=$(ul_t_tmp); ud_new=$ud_bk/created.lst; : > "$ud_new"
  ud_del=$ud_bk/deleted.lst; : > "$ud_del"
  if [ -d "$1/tree" ]; then
    ( cd "$1/tree" && find . -type f -print ) | sed 's|^\./||' | while IFS= read -r ud_f; do
      if [ -e "$ud_tree/$ud_f" ]; then
        mkdir -p "$ud_bk/saved/$(dirname "$ud_f")"; cp -p "$ud_tree/$ud_f" "$ud_bk/saved/$ud_f"
      else
        printf '%s\n' "$ud_f" >> "$ud_new"
      fi
      mkdir -p "$ud_tree/$(dirname "$ud_f")"; cp -p "$1/tree/$ud_f" "$ud_tree/$ud_f"
    done
  fi
  if [ -f "$1/delete" ]; then
    while IFS= read -r ud_f; do
      [ -n "$ud_f" ] && [ -e "$ud_tree/$ud_f" ] || continue
      mkdir -p "$ud_bk/saved/$(dirname "$ud_f")"; cp -p "$ud_tree/$ud_f" "$ud_bk/saved/$ud_f"
      rm -f "$ud_tree/$ud_f"
    done < "$1/delete"
  fi
  un_exec "$ud_tree" "$2"
  while IFS= read -r ud_f; do [ -n "$ud_f" ] && rm -f "$ud_tree/$ud_f"; done < "$ud_new"
  if [ -d "$ud_bk/saved" ]; then cp -Rp "$ud_bk/saved/." "$ud_tree/"; fi
  rm -rf "$ud_bk"
}

un_fm_check() { # NOTEFILE : prints the value of the check: key ("" when absent)
  awk '
    NR == 1 && $0 != "---" { exit }
    NR > 1 && $0 == "---" { exit }
    /^check:/ { v = $0; sub(/^check:[ \t]*/, "", v); gsub(/^"|"$|^'\''|'\''$/, "", v); sub(/[ \t]+$/, "", v); print v; exit }
  ' "$1"
}

# --------------------------------------------------------------------- runner
un_run() { # NOTES_DIR FIXTURES_DIR GOOD_OVERLAY LINT_FLAGS (the last two may be empty)
  ur_notes=$1; ur_fx=$2; ur_good=$3; ur_lintflags=$4
  UN_PASS=0; UN_FAIL=0
  ur_n=0
  for ur_md in "$ur_notes"/*/*.md; do
    [ -f "$ur_md" ] || continue
    case ${ur_md##*/} in README.md) continue;; esac
    ur_n=$((ur_n + 1))
  done
  if [ "$ur_n" = 0 ]; then
    printf 'notes=none\n'
    printf 'runner pass=0 fail=0\n'
    return 0
  fi
  if ! un_build_trees; then
    un_say BAD trees "the template, sanitized and adopted trees could not be built"
    printf 'runner pass=%s fail=%s\n' "$UN_PASS" "$UN_FAIL"
    return 1
  fi
  [ -z "$ur_good" ] || [ ! -d "$ur_good" ] || un_overlay_all "$ur_good"

  # the linter over the whole notes folder (root = the template tree)
  ur_lroot=$UN_ROOT
  [ -z "$ur_good" ] || ur_lroot=$UN_TPL
  # shellcheck disable=SC2086
  ur_lo=$(cd "$ur_lroot" && "$SH" "$UN_TOOLS/updates-lint.sh" --root "$ur_lroot" --notes-dir "$ur_notes" $ur_lintflags 2>&1)
  ur_lrc=$?
  ur_ls=$(printf '%s\n' "$ur_lo" | tail -n 1)
  case $ur_ls in
    *"problems=0 "*|*"problems=0") [ "$ur_lrc" = 0 ] && un_say ok lint "$ur_ls" || un_say BAD lint "exit $ur_lrc: $ur_ls";;
    *) un_say BAD lint "$ur_ls"; printf '%s\n' "$ur_lo" | grep '^problem ' | head -5 | sed 's/^/  /';;
  esac

  for ur_md in "$ur_notes"/*/*.md; do
    [ -f "$ur_md" ] || continue
    case ${ur_md##*/} in README.md) continue;; esac
    ur_id=${ur_md##*/}; ur_id=${ur_id%.md}
    ur_dir=${ur_md%/*}
    ur_chk=$(un_fm_check "$ur_md")
    if [ -z "$ur_chk" ] || [ "$ur_chk" = none ]; then
      un_say ok "$ur_id" "check: none, nothing executable to prove"
      continue
    fi
    ur_cf=$ur_dir/$ur_chk
    if [ ! -f "$ur_cf" ]; then
      un_say BAD "$ur_id" "check file $ur_chk is missing"
      continue
    fi
    ur_real=0
    for ur_pair in "template:$UN_ROOT" "sanitized:$UN_SAN" "adopted:$UN_ADO"; do
      ur_lab=${ur_pair%%:*}; ur_tree=${ur_pair#*:}
      [ "$ur_lab" = template ] && [ -n "$ur_good" ] && ur_tree=$UN_TPL
      un_exec "$ur_tree" "$ur_cf"
      if [ "$UN_RC" = 0 ]; then
        case $UN_LAST in
          skip=*) un_say ok "$ur_id" "$ur_lab tree: $UN_LAST";;
          *) ur_real=$((ur_real + 1)); un_say ok "$ur_id" "$ur_lab tree: holds";;
        esac
      else
        un_say BAD "$ur_id" "$ur_lab tree: check failed (exit $UN_RC): $UN_LAST"
      fi
    done
    # A project-data note's file is fork-owned and never in the template (or any shipped
    # tree), so its check legitimately skips everywhere; the planted defect proves it.
    ur_pd=$(awk '
      NR == 1 && $0 != "---" { exit }
      NR > 1 && $0 == "---" { exit }
      /^project-data:/ { v = $0; sub(/^project-data:[ \t]*/, "", v); sub(/[ \t]+$/, "", v); print v; exit }
    ' "$ur_md")
    if [ "$ur_real" = 0 ] && [ "$ur_pd" != true ]; then
      un_say BAD "$ur_id" "check skipped in all three trees: it never proved anything (need at least one real pass)"
    fi
    if [ ! -d "$ur_fx/$ur_id" ]; then
      un_say BAD "$ur_id" "no defect fixture directory $ur_fx/$ur_id"
      continue
    fi
    un_exec_defect "$ur_fx/$ur_id" "$ur_cf"
    if [ "$UN_RC" = 0 ]; then
      un_say BAD "$ur_id" "check cannot fail: it passed on the planted defect (exit 0)"
    else
      case $UN_LAST in
        hint=?*) un_say ok "$ur_id" "defect fixture fails with a hint";;
        *) un_say BAD "$ur_id" "defect fixture failed (exit $UN_RC) but the last line is not a hint=: $UN_LAST";;
      esac
    fi
  done
  printf 'runner pass=%s fail=%s\n' "$UN_PASS" "$UN_FAIL"
  [ "$UN_FAIL" = 0 ]
}
