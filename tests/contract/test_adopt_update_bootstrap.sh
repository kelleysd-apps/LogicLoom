#!/usr/bin/env bash
# Contract Tests: `npx logicloom update-bootstrap`  (design §3.3, §11 decision 2)
#
# A 6.x copy whose old /update-framework cannot deliver the new updater — a
# missing or unreachable .sdd-sync-ref, e.g. the c6092b0 stamp the v6.3.0 /
# v6.4.1 / v6.5.0 tag clones carry — is repaired by installing EXACTLY the
# updater bundle, so /update-loom can run. This suite pins:
#
#   1. the `updater` payload group is DERIVED from BUNDLE.sha256 (cannot drift)
#      and every member is something the package actually ships
#   2. a template clone and an adopted install both get exactly the group, the
#      fixture's own `--status` then says bundle=complete, the adopted install's
#      receipt gains one run and a template clone gets no receipt at all
#   3. nothing outside the group is written (tree diff), nothing is committed
#   4. .sdd-sync-ref: left alone when sound; when missing / the c6092b0 stamp it
#      is explained and written ONLY after an explicit yes (flag or prompt)
#   5. refusals: dirty tree, an existing differing file without confirmation,
#      a tampered payload, a symlink in the way, a damaged receipt — each writes
#      nothing
#   6. the already-adopted refusal still applies to plain `init`
#   7. review round 1 (the pointer is written ONLY when it is provably unusable;
#      Ctrl-C is a "no" and a non-zero exit; temp files are random and only ours;
#      a file that fails its hash after landing is recorded and never called
#      verified; uninstall never deletes a file that was the user's before;
#      skip-worktree / assume-unchanged paths refuse; ignored paths are reported;
#      CRLF-only differences are not "differs"; plus the payload-tamper, symlinked
#      parent, exit-4 and receipt-field cases)
#
# Fixtures are the REAL v6.6.2 tag tree (git archive v6.6.2) built in a temp dir;
# this repository's own git state is never touched. The updater payload is this
# working tree's bundle files, so the test follows the bundle as it changes.
#
# bash 3.2 safe: no associative arrays, no mapfile, no [[ -v ]], no ${var,,}.
set -uo pipefail

PASS=0; FAIL=0; TOTAL=0
assert() {
  TOTAL=$((TOTAL + 1)); desc="$1"; condition="$2"
  if eval "$condition"; then echo "  ✅ PASS: $desc"; PASS=$((PASS + 1))
  else echo "  ❌ FAIL: $desc"; FAIL=$((FAIL + 1)); fi
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null)"; then :; else
  ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
fi
cd "$ROOT"

PKG="$ROOT/packaging/adopt"
CLI="$PKG/bin/logicloom.js"
LIB="$PKG/lib/update-bootstrap.js"
MANIFEST="$PKG/payload-manifest.txt"
BUNDLE_REL="plugins/loom-maintenance/updates/BUNDLE.sha256"

echo "🧪 Adopt update-bootstrap Contract Tests"
echo "========================================"
echo ""

# Same vacuous-green-but-fail-closed shape as the suites beside this one:
# `packaging` is a template-strip entry, so it does not exist in a shipped tree.
IS_TRACKED=no
if git -C "$ROOT" ls-files --error-unmatch "$CLI" >/dev/null 2>&1; then IS_TRACKED=yes; fi
if [ ! -f "$CLI" ] && [ "$IS_TRACKED" = no ]; then
  echo "  ⏭  SKIP: no packaging/adopt/bin/logicloom.js and none tracked —"
  echo "     this is a stripped or customer tree, where packaging/ never exists."
  echo ""
  echo "Results: $PASS passed, $FAIL failed, $TOTAL total"
  exit 0
fi
if ! command -v node >/dev/null 2>&1; then
  echo "  ⏭  SKIP: node is not on PATH; the installer cannot be exercised."
  echo ""
  echo "Results: $PASS passed, $FAIL failed, $TOTAL total"
  exit 0
fi

assert "the update-bootstrap library exists" "[ -f \"$LIB\" ]"
assert "the bundle listing exists" "[ -f \"$ROOT/$BUNDLE_REL\" ]"
if [ ! -f "$LIB" ] || [ ! -f "$ROOT/$BUNDLE_REL" ]; then
  echo ""; echo "Results: $PASS passed, $FAIL failed, $TOTAL total"; exit 1
fi

# The fixtures are the real v6.6.2 tag. On a maintainer tree a missing tag is a
# shallow checkout, which would silently skip everything below — so it FAILS.
if ! git -C "$ROOT" rev-parse -q --verify 'v6.6.2^{commit}' >/dev/null 2>&1; then
  assert "tag v6.6.2 resolves (fetch tags / fetch-depth: 0)" "false"
  echo ""; echo "Results: $PASS passed, $FAIL failed, $TOTAL total"; exit 1
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/loom-update-bootstrap.XXXXXX")"
cleanup() { [ -n "${TMP:-}" ] && [ -z "${KEEP_TMP:-}" ] && rm -rf "$TMP"; }
trap cleanup EXIT

git_quiet() { git -C "$1" -c user.email=t@t -c user.name=t -c commit.gpgsign=false "${@:2}" >/dev/null 2>&1; }

# ── the updater payload this test owns ───────────────────────────────────────
# Exactly the bundle files (copied from THIS working tree) plus the listing, and
# a .sdd-sync-ref carrying a known "upstream tip". Built from BUNDLE.sha256 with
# awk, independently of the code under test.
TIP="1111111111111111111111111111111111111111"
UPD="$TMP/updater-payload"
mkdir -p "$UPD"
EXPECT="$TMP/expected-paths.txt"
{ awk 'NF >= 2 { print $2 }' "$ROOT/$BUNDLE_REL"; echo "$BUNDLE_REL"; } | LC_ALL=C sort -u > "$EXPECT"
NEXPECT="$(wc -l < "$EXPECT" | tr -d ' ')"
while IFS= read -r rel; do
  mkdir -p "$UPD/$(dirname "$rel")"
  cp -p "$ROOT/$rel" "$UPD/$rel"
done < "$EXPECT"
printf '%s\n' "$TIP" > "$UPD/.sdd-sync-ref"
# The listing in the PAYLOAD copy is recomputed from the files just copied. Whether
# this tree's committed BUNDLE.sha256 matches this tree is test_update_bundle.sh's
# claim, and it can lag a file edited moments ago; this suite's claim is what the
# installer does with a payload whose listing is consistent (and, below, with one
# that is not). The PATHS are still the real listing's, so the group test is real.
hash_of() { shasum -a 256 "$1" | awk '{print $1}'; }
: > "$UPD/$BUNDLE_REL"
while IFS= read -r rel; do
  [ "$rel" = "$BUNDLE_REL" ] && continue
  printf '%s  %s\n' "$(hash_of "$UPD/$rel")" "$rel" >> "$UPD/$BUNDLE_REL"
done < "$EXPECT"

assert "the bundle names at least 20 files (sanity)" "[ \"$NEXPECT\" -ge 20 ]"

# ── 1. the group is derived and covered ──────────────────────────────────────
echo ""
echo "── 1. the \`updater\` group ──"
assert "payload-manifest.txt declares the updater group with a #@group directive" \
  "grep -qE '^#@group updater :: $BUNDLE_REL\$' \"$MANIFEST\""
assert "the manifest header documents the directive (grammar in the file's own style)" \
  "grep -q 'PAYLOAD GROUPS' \"$MANIFEST\""
node -e '
  const m = require(process.argv[1] + "/lib/manifest");
  const u = require(process.argv[1] + "/lib/update-bootstrap");
  const fs = require("fs");
  const parsed = m.load(process.argv[2]);
  const g = u.resolveGroup({ manifest: parsed, payloadRoot: process.argv[3], group: "updater" });
  if (g.error) { console.error(g.error); process.exit(1); }
  const want = fs.readFileSync(process.argv[4], "utf8").trim().split("\n").sort();
  const got = g.members.map((x) => x.rel).sort();
  if (JSON.stringify(want) !== JSON.stringify(got)) { console.error("group != bundle+listing"); process.exit(1); }
' "$PKG" "$MANIFEST" "$UPD" "$EXPECT" 2>"$TMP/group.err"
GRC=$?
assert "the group is exactly BUNDLE.sha256's paths plus the listing itself" "[ $GRC -eq 0 ]"
node -e '
  const m = require(process.argv[1] + "/lib/manifest");
  const parsed = m.load(process.argv[2]);
  const fs = require("fs");
  const bad = [];
  for (const rel of fs.readFileSync(process.argv[3], "utf8").trim().split("\n")) {
    const inc = parsed.includes.some((e) => m.globToRegExp(e.path).test(rel));
    if (!inc || m.isExcluded(parsed, rel, false)) bad.push(rel);
  }
  if (bad.length) { console.error(bad.join("\n")); process.exit(1); }
' "$PKG" "$MANIFEST" "$EXPECT" 2>"$TMP/cover.err"
CRC=$?
assert "every group member is covered by an include: row and no exclude: row (the package ships it)" \
  "[ $CRC -eq 0 ]"

# ── helpers ──────────────────────────────────────────────────────────────────
BS() { node "$CLI" update-bootstrap "$@"; }

# status_of <fixture> — the fixture's OWN engine, with a throwaway upstream URL so
# the test never touches the network.
status_of() {
  ( cd "$1" && sh plugins/loom-maintenance/scripts/update-loom.sh \
      --upstream-url "$TMP/no-such-upstream.git" --i-am-pointing-at-a-fork --status 2>/dev/null )
}

# bundle_of <fixture> — the one line `bundle=...`. Not `grep -q` in the pipeline:
# under pipefail an early-exiting grep SIGPIPEs the producer and fails the assert.
bundle_of() { status_of "$1" | grep '^bundle=' | head -1; }

# written_set <fixture> — every path git sees as new/modified, one per line, sorted.
written_set() {
  git -C "$1" status --porcelain --untracked-files=all 2>/dev/null | sed -E 's/^.. //' | LC_ALL=C sort
}

# Master fixtures, copied per scenario so each starts from a known tree.
make_template() {
  mkdir -p "$1"
  git -C "$ROOT" archive v6.6.2 | tar -x -C "$1"
  git -C "$1" init -q -b main
  git_quiet "$1" add -A
  git_quiet "$1" commit -m "v6.6.2 template clone"
}

V662="$TMP/v662-tree"; mkdir -p "$V662"
git -C "$ROOT" archive v6.6.2 | tar -x -C "$V662"
V662_STAMP="$(tr -d '[:space:]' < "$V662/.sdd-sync-ref")"
# The v6.6.2 tag predates two workspace stubs the current manifest includes; add
# them so the payload is v6.6.2-shaped but installable by today's \`init\`.
mkdir -p "$V662/artifacts"
[ -e "$V662/artifacts/.gitkeep" ] || : > "$V662/artifacts/.gitkeep"
[ -e "$V662/artifacts/README.md" ] || printf '# artifacts\n' > "$V662/artifacts/README.md"

TPL="$TMP/tpl-master"; make_template "$TPL"

ADP="$TMP/adp-master"
mkdir -p "$ADP"
git -C "$ADP" init -q -b main
printf '# customer repo\n' > "$ADP/README.md"
git_quiet "$ADP" add -A
git_quiet "$ADP" commit -m "customer's own repo"
node "$CLI" init "$ADP" --payload "$V662" --apply --only=all --claude-md=rules > "$TMP/adp-init.out" 2>&1
ADP_INIT_RC=$?
assert "setup: the adopted fixture installs (init --apply --only=all on the v6.6.2 payload)" \
  "[ \"$ADP_INIT_RC\" = 0 ] && [ -f \"$ADP/.logicloom-adopt-receipt.json\" ]"
git_quiet "$ADP" add -A
git_quiet "$ADP" commit -m "adopted v6.6.2"

assert "setup: neither fixture has the updater yet" \
  "[ ! -e \"$TPL/$BUNDLE_REL\" ] && [ ! -e \"$ADP/$BUNDLE_REL\" ]"

# ── 2. CLI surface ───────────────────────────────────────────────────────────
echo ""
echo "── 2. CLI surface ──"
node "$CLI" --help > "$TMP/help.out" 2>&1
assert "main usage advertises update-bootstrap" "grep -q 'update-bootstrap' \"$TMP/help.out\""
assert "main usage still says init is the ONLY subcommand that installs LogicLoom" \
  "grep -q 'ONLY subcommand' \"$TMP/help.out\""
assert "main usage still does not mention the hidden alias" "! grep -q 'adopt' \"$TMP/help.out\""
BS --help > "$TMP/bshelp.out" 2>&1; HRC=$?
assert "update-bootstrap --help exits 0" "[ $HRC = 0 ]"
assert "its help names the flags (--replace-differing, --set-sync-ref, --dry-run, --payload)" \
  "grep -q -- '--replace-differing' \"$TMP/bshelp.out\" && grep -q -- '--set-sync-ref' \"$TMP/bshelp.out\" && grep -q -- '--dry-run' \"$TMP/bshelp.out\" && grep -q -- '--payload' \"$TMP/bshelp.out\""
assert "its help says it commits nothing and runs nothing else" \
  "grep -qi 'commits nothing' \"$TMP/bshelp.out\""
BS "$TPL" --frobnicate > /dev/null 2> "$TMP/badopt.err"; BRC=$?
assert "an unknown option is a usage error (exit 2)" "[ $BRC = 2 ]"
BS "$TPL" --force > /dev/null 2> "$TMP/force.err"; FRC=$?
assert "there is no --force here either (exit 2)" "[ $FRC = 2 ]"

# ── 3. template clone ────────────────────────────────────────────────────────
echo ""
echo "── 3. a template clone ──"
T1="$TMP/t1"; cp -R "$TPL" "$T1"
HEAD_BEFORE="$(git -C "$T1" rev-parse HEAD)"
SYNC_BEFORE="$(cat "$T1/.sdd-sync-ref")"
BS "$T1" --payload "$UPD" < /dev/null > "$TMP/t1.out" 2>&1; T1RC=$?
assert "installs (exit 0, non-interactive, no flags)" "[ $T1RC = 0 ]"
assert "the clone's own --status now prints bundle=complete" "[ \"\$(bundle_of \"$T1\")\" = bundle=complete ]"
written_set "$T1" > "$TMP/t1.written"
assert "exactly the updater group landed — nothing else is new or modified" \
  "diff -q \"$EXPECT\" \"$TMP/t1.written\" >/dev/null"
assert "no receipt was created for a template clone" "[ ! -e \"$T1/.logicloom-adopt-receipt.json\" ]"
assert "nothing was committed (HEAD unchanged)" "[ \"\$(git -C \"$T1\" rev-parse HEAD)\" = \"$HEAD_BEFORE\" ]"
assert "the report prints the exact files written (spot-check: the engine and the listing)" \
  "grep -q 'plugins/loom-maintenance/scripts/update-loom.sh' \"$TMP/t1.out\" && grep -q '$BUNDLE_REL' \"$TMP/t1.out\""
assert "the report says to commit and then run /update-loom" \
  "grep -q '/update-loom' \"$TMP/t1.out\" && grep -qi 'commit' \"$TMP/t1.out\""
assert "the v6.6.2 stamp is not a local commit here: that is \"cannot tell\", so the report does NOT offer to overwrite it" \
  "! grep -q 'every 7.0.0 improvement will still be offered' \"$TMP/t1.out\" && grep -q 'will judge this pointer when it runs' \"$TMP/t1.out\""
assert "non-interactive with no --set-sync-ref: .sdd-sync-ref is left alone" \
  "[ \"\$(cat \"$T1/.sdd-sync-ref\")\" = \"$SYNC_BEFORE\" ]"
assert "...and the report does not dangle --set-sync-ref as a way to overwrite it" \
  "! grep -q 'run again with --set-sync-ref' \"$TMP/t1.out\""

# a second run is a no-op that says so, even before anything is committed
cp "$T1/.sdd-sync-ref" "$TMP/t1.ref"
BS "$T1" --payload "$UPD" < /dev/null > "$TMP/t1b.out" 2>&1; T1BRC=$?
written_set "$T1" > "$TMP/t1b.written"
assert "a second run exits 0 and says there was nothing to do" \
  "[ $T1BRC = 0 ] && grep -qi 'nothing to write' \"$TMP/t1b.out\""
assert "...and wrote nothing new" "diff -q \"$TMP/t1.written\" \"$TMP/t1b.written\" >/dev/null"

# ── 4. adopted install ───────────────────────────────────────────────────────
echo ""
echo "── 4. an adopted install ──"
A1="$TMP/a1"; cp -R "$ADP" "$A1"
RUNS_BEFORE="$(node -e 'console.log(JSON.parse(require("fs").readFileSync(process.argv[1],"utf8")).runs.length)' "$A1/.logicloom-adopt-receipt.json")"
cp "$A1/.logicloom-adopt-receipt.json" "$TMP/a1.receipt.before"
A_HEAD="$(git -C "$A1" rev-parse HEAD)"
BS "$A1" --payload "$UPD" < /dev/null > "$TMP/a1.out" 2>&1; A1RC=$?
assert "installs into an adopted copy (exit 0) — the already-adopted refusal is bypassed for this subcommand" "[ $A1RC = 0 ]"
assert "the adopted copy's own --status prints bundle=complete" "[ \"\$(bundle_of \"$A1\")\" = bundle=complete ]"
written_set "$A1" | grep -v '^\.logicloom-adopt-receipt\.json$' > "$TMP/a1.written"
assert "exactly the updater group landed (plus only the receipt bookkeeping)" \
  "diff -q \"$EXPECT\" \"$TMP/a1.written\" >/dev/null"
node -e '
  const r = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
  const before = JSON.parse(require("fs").readFileSync(process.argv[3], "utf8"));
  const want = require("fs").readFileSync(process.argv[2], "utf8").trim().split("\n").sort();
  const run = r.runs[r.runs.length - 1];
  const files = run.wrote.filter((w) => w.kind === "file").map((w) => w.path).sort();
  const ok = r.runs.length === before.runs.length + 1
    && JSON.stringify(r.runs.slice(0, before.runs.length)) === JSON.stringify(before.runs)
    && run.status === "complete"
    && JSON.stringify(run.only) === JSON.stringify(["updater"])
    && JSON.stringify(files) === JSON.stringify(want)
    && run.wrote.filter((w) => w.kind === "file").every((w) => /^sha256:[0-9a-f]{64}$/.test(w.sha256));
  process.exit(ok ? 0 : 1);
' "$A1/.logicloom-adopt-receipt.json" "$EXPECT" "$TMP/a1.receipt.before"
ARC=$?
assert "the receipt gains exactly one run (only: updater, complete) listing every file written with a sha256; earlier runs untouched" \
  "[ $ARC -eq 0 ] && [ \"$RUNS_BEFORE\" -ge 1 ]"
assert "nothing was committed (HEAD unchanged)" "[ \"\$(git -C \"$A1\" rev-parse HEAD)\" = \"$A_HEAD\" ]"
assert "the report names the install type as adopted and that a receipt run was recorded" \
  "grep -qi 'adopted' \"$TMP/a1.out\" && grep -qi 'receipt' \"$TMP/a1.out\""

cp "$A1/.logicloom-adopt-receipt.json" "$TMP/a1.receipt.mid"
BS "$A1" --payload "$UPD" < /dev/null > "$TMP/a1b.out" 2>&1; A1BRC=$?
assert "a second run on the adopted copy is a no-op (exit 0)..." "[ $A1BRC = 0 ] && grep -qi 'nothing to write' \"$TMP/a1b.out\""
assert "...and records no new receipt run" "cmp -s \"$A1/.logicloom-adopt-receipt.json\" \"$TMP/a1.receipt.mid\""

# the already-adopted refusal still applies to plain init
node "$CLI" init "$ADP" --payload "$V662" --json > "$TMP/adp-plan.json" 2>/dev/null
assert "plain \`init --json\` on the adopted copy still reports ALREADY-ADOPTED as blocking" \
  "node -e 'p=require(\"$TMP/adp-plan.json\");process.exit(p.preconditions.blocking.some(b=>b.code===\"ALREADY-ADOPTED\")?0:1)'"
node "$CLI" init "$A1" --payload "$V662" --json > "$TMP/a1-plan.json" 2>/dev/null
assert "...and still does after update-bootstrap ran (the bypass is for this subcommand only)" \
  "node -e 'p=require(\"$TMP/a1-plan.json\");process.exit(p.preconditions.blocking.some(b=>b.code===\"ALREADY-ADOPTED\")||p.preconditions.all.some(b=>b.code===\"ALREADY-ADOPTED\")?0:1)'"

# ── 5. .sdd-sync-ref ─────────────────────────────────────────────────────────
echo ""
echo "── 5. the update pointer (.sdd-sync-ref) ──"

# 5a. missing + --set-sync-ref
S1="$TMP/s1"; cp -R "$TPL" "$S1"
rm "$S1/.sdd-sync-ref"; git_quiet "$S1" add -A; git_quiet "$S1" commit -m "pointer deleted"
BS "$S1" --payload "$UPD" --set-sync-ref < /dev/null > "$TMP/s1.out" 2>&1; S1RC=$?
assert "missing pointer + --set-sync-ref: exit 0" "[ $S1RC = 0 ]"
assert "...the pointer is written to the upstream tip this package carries" \
  "[ \"\$(cat \"$S1/.sdd-sync-ref\")\" = \"$TIP\" ]"
assert "...and the explanation was printed before it was written" \
  "grep -q 'every 7.0.0 improvement will still be offered' \"$TMP/s1.out\" && grep -q 'two-way' \"$TMP/s1.out\""
written_set "$S1" > "$TMP/s1.written"
{ cat "$EXPECT"; echo ".sdd-sync-ref"; } | LC_ALL=C sort > "$TMP/s1.expect"
assert "...and only the group plus .sdd-sync-ref changed" "diff -q \"$TMP/s1.expect\" \"$TMP/s1.written\" >/dev/null"

# 5b. missing, no flag, non-interactive: left alone and explained
S2="$TMP/s2"; cp -R "$TPL" "$S2"
git_quiet "$S2" rm -q .sdd-sync-ref; git_quiet "$S2" commit -m "pointer deleted"
BS "$S2" --payload "$UPD" < /dev/null > "$TMP/s2.out" 2>&1; S2RC=$?
assert "missing pointer, no flag, no terminal: still installs the bundle (exit 0)" "[ $S2RC = 0 ] && [ \"\$(bundle_of \"$S2\")\" = bundle=complete ]"
assert "...and does NOT create .sdd-sync-ref" "[ ! -e \"$S2/.sdd-sync-ref\" ]"
assert "...and explains what it would mean and how to say yes" \
  "grep -q 'every 7.0.0 improvement will still be offered' \"$TMP/s2.out\" && grep -q -- '--set-sync-ref' \"$TMP/s2.out\""

# 5c. the c6092b0 stamp: interactive no -> untouched; flag -> written
C6="c6092b0862562f306769ce742be5665fa0827c10"
mk_c6() { cp -R "$TPL" "$1"; printf '%s\n' "$C6" > "$1/.sdd-sync-ref"; git_quiet "$1" add -A; git_quiet "$1" commit -m "c6092b0 stamp"; }
drive() { # <fixture> <yes|no> <extra-js-opts> -> runs the library with a stubbed prompt
  node -e '
    const b = require(process.argv[1] + "/lib/update-bootstrap");
    const answer = process.argv[3] === "yes";
    const asked = [];
    b.run({ pkgRoot: process.argv[1], pkgName: "logicloom", pkgVersion: "t", target: process.argv[2],
            payload: process.argv[4], manifest: process.argv[5],
            ask: async (q) => { asked.push(q); return answer; },
            out: (s) => console.log(s) })
      .then((r) => { console.log("ASKED=" + asked.length); process.exit(r.exitCode); });
  ' "$PKG" "$1" "$2" "$UPD" "$MANIFEST"
}
C1="$TMP/c1"; mk_c6 "$C1"
drive "$C1" no > "$TMP/c1.out" 2>&1; C1RC=$?
assert "c6092b0 stamp + interactive NO: bundle installed (exit 0)" "[ $C1RC = 0 ] && [ \"\$(bundle_of \"$C1\")\" = bundle=complete ]"
assert "...the stamp is untouched" "[ \"\$(cat \"$C1/.sdd-sync-ref\")\" = \"$C6\" ]"
assert "...the user was asked exactly once, after an explanation" \
  "grep -q '^ASKED=1\$' \"$TMP/c1.out\" && grep -q 'every 7.0.0 improvement will still be offered' \"$TMP/c1.out\""
assert "...and the report says it left the pointer alone" "grep -qi 'left .sdd-sync-ref alone\\|left alone' \"$TMP/c1.out\""
C2="$TMP/c2"; mk_c6 "$C2"
drive "$C2" yes > "$TMP/c2.out" 2>&1; C2RC=$?
assert "c6092b0 stamp + interactive YES: pointer becomes the upstream tip" "[ $C2RC = 0 ] && [ \"\$(cat \"$C2/.sdd-sync-ref\")\" = \"$TIP\" ]"
C3="$TMP/c3"; mk_c6 "$C3"
BS "$C3" --payload "$UPD" < /dev/null > "$TMP/c3.out" 2>&1
assert "c6092b0 stamp + non-interactive, no flag: untouched and explained" \
  "[ \"\$(cat \"$C3/.sdd-sync-ref\")\" = \"$C6\" ] && grep -q 'every 7.0.0 improvement will still be offered' \"$TMP/c3.out\""

# 5d. a sound pointer is left alone, flag or not
G1="$TMP/g1"; cp -R "$TPL" "$G1"
GA="$(git -C "$G1" rev-parse HEAD)"
printf '%s\n' "$GA" > "$G1/.sdd-sync-ref"; git_quiet "$G1" add -A; git_quiet "$G1" commit -m "pointer at A"
git -C "$G1" update-ref refs/loom-upstream/main "$(git -C "$G1" rev-parse HEAD)"
BS "$G1" --payload "$UPD" --set-sync-ref < /dev/null > "$TMP/g1.out" 2>&1; G1RC=$?
assert "a pointer that is an ancestor of the fetched upstream is left alone even with --set-sync-ref" \
  "[ $G1RC = 0 ] && [ \"\$(cat \"$G1/.sdd-sync-ref\")\" = \"$GA\" ]"
assert "...and the report says the pointer is fine" "grep -qi 'pointer is fine\\|is fine' \"$TMP/g1.out\""

# ── 6. refusals write nothing ────────────────────────────────────────────────
echo ""
echo "── 6. refusals ──"
nothing_new() { # <fixture> -> true when no bundle file was created
  [ ! -e "$1/plugins/loom-maintenance/scripts/update-loom.sh" ] && [ ! -e "$1/$BUNDLE_REL" ]
}

D1="$TMP/d1"; cp -R "$TPL" "$D1"
printf '\n# local edit\n' >> "$D1/CLAUDE.md"
BS "$D1" --payload "$UPD" < /dev/null > "$TMP/d1.out" 2>&1; D1RC=$?
assert "a tracked change anywhere refuses (exit 1)..." "[ $D1RC = 1 ]"
assert "...says the tree is not clean and to commit first..." "grep -qi 'uncommitted\\|not clean\\|commit' \"$TMP/d1.out\""
assert "...and writes nothing" "nothing_new \"$D1\""

D2="$TMP/d2"; cp -R "$TPL" "$D2"
mkdir -p "$D2/.claude/agents"; printf 'my own agent\n' > "$D2/.claude/agents/update-adapter.md"
BS "$D2" --payload "$UPD" < /dev/null > "$TMP/d2.out" 2>&1; D2RC=$?
assert "an UNTRACKED file at a group path that differs refuses (exit 1)..." "[ $D2RC = 1 ]"
assert "...and writes nothing else" "nothing_new \"$D2\" && [ \"\$(cat \"$D2/.claude/agents/update-adapter.md\")\" = 'my own agent' ]"

E1="$TMP/e1"; cp -R "$TPL" "$E1"
mkdir -p "$E1/.claude/agents"; printf 'my customised adapter\n' > "$E1/.claude/agents/update-adapter.md"
git_quiet "$E1" add -A; git_quiet "$E1" commit -m "customised adapter"
BS "$E1" --payload "$UPD" < /dev/null > "$TMP/e1.out" 2>&1; E1RC=$?
assert "a committed, differing file at a group path refuses without confirmation (exit 1)..." "[ $E1RC = 1 ]"
assert "...names which file differs..." "grep -q '.claude/agents/update-adapter.md' \"$TMP/e1.out\""
assert "...names the flag that confirms..." "grep -q -- '--replace-differing' \"$TMP/e1.out\""
assert "...writes nothing and leaves the file as it was" \
  "nothing_new \"$E1\" && [ \"\$(cat \"$E1/.claude/agents/update-adapter.md\")\" = 'my customised adapter' ]"
drive "$E1" no > "$TMP/e1n.out" 2>&1; E1NRC=$?
assert "interactive NO to the replacement refuses too (exit 1) and writes nothing" \
  "[ $E1NRC = 1 ] && nothing_new \"$E1\" && grep -q '^ASKED=1\$' \"$TMP/e1n.out\""
E2="$TMP/e2"; cp -R "$E1" "$E2"
BS "$E2" --payload "$UPD" --replace-differing < /dev/null > "$TMP/e2.out" 2>&1; E2RC=$?
assert "--replace-differing replaces it (exit 0) and the bundle completes" \
  "[ $E2RC = 0 ] && [ \"\$(bundle_of \"$E2\")\" = bundle=complete ]"
assert "...the replaced file is the packaged one" "cmp -s \"$E2/.claude/agents/update-adapter.md\" \"$UPD/.claude/agents/update-adapter.md\""
assert "...and the report lists it as replaced" "grep -qi 'replaced' \"$TMP/e2.out\""
E3="$TMP/e3"; cp -R "$E1" "$E3"
drive "$E3" yes > "$TMP/e3.out" 2>&1; E3RC=$?
assert "interactive YES to the replacement replaces it" \
  "[ $E3RC = 0 ] && cmp -s \"$E3/.claude/agents/update-adapter.md\" \"$UPD/.claude/agents/update-adapter.md\""

H1="$TMP/h1"; cp -R "$TPL" "$H1"
BS "$H1" --payload "$UPD" --dry-run < /dev/null > "$TMP/h1.out" 2>&1; H1RC=$?
assert "--dry-run exits 0, reports what it would write, and writes nothing" \
  "[ $H1RC = 0 ] && nothing_new \"$H1\" && [ -z \"\$(written_set \"$H1\")\" ] && grep -qi 'would' \"$TMP/h1.out\""

# tampered payload: a member whose bytes do not match the listing
P1="$TMP/p1"; cp -R "$TPL" "$P1"
UPD_BAD="$TMP/updater-payload-bad"; cp -R "$UPD" "$UPD_BAD"
printf '\n# tampered\n' >> "$UPD_BAD/plugins/loom-maintenance/scripts/update-loom.sh"
BS "$P1" --payload "$UPD_BAD" < /dev/null > "$TMP/p1.out" 2>&1; P1RC=$?
assert "a payload file that does not match BUNDLE.sha256 refuses (exit 3) and writes nothing" \
  "[ $P1RC = 3 ] && nothing_new \"$P1\" && grep -q 'update-loom.sh' \"$TMP/p1.out\""

# a symlink in the way
L1="$TMP/l1"; cp -R "$TPL" "$L1"
mkdir -p "$L1/plugins/loom-maintenance/scripts"
ln -s /etc/hosts "$L1/plugins/loom-maintenance/scripts/update-loom.sh"
git_quiet "$L1" add -A; git_quiet "$L1" commit -m "symlink in the way"
BS "$L1" --payload "$UPD" --replace-differing < /dev/null > "$TMP/l1.out" 2>&1; L1RC=$?
assert "a symlink at a group path refuses even with --replace-differing (exit 1), untouched" \
  "[ $L1RC = 1 ] && [ -L \"$L1/plugins/loom-maintenance/scripts/update-loom.sh\" ] && [ ! -e \"$L1/$BUNDLE_REL\" ]"

# a damaged receipt
R1="$TMP/r1"; cp -R "$ADP" "$R1"
printf 'not json at all\n' > "$R1/.logicloom-adopt-receipt.json"
git_quiet "$R1" add -A; git_quiet "$R1" commit -m "damaged receipt"
BS "$R1" --payload "$UPD" < /dev/null > "$TMP/r1.out" 2>&1; R1RC=$?
assert "a receipt that exists but cannot be read refuses (exit 1) and writes nothing" \
  "[ $R1RC = 1 ] && nothing_new \"$R1\" && [ \"\$(cat \"$R1/.logicloom-adopt-receipt.json\")\" = 'not json at all' ]"

# not a git repository
N1="$TMP/n1"; mkdir -p "$N1"
BS "$N1" --payload "$UPD" < /dev/null > "$TMP/n1.out" 2>&1; N1RC=$?
assert "a directory that is not a git repository refuses (exit 1)" "[ $N1RC = 1 ] && [ -z \"\$(ls -A \"$N1\")\" ]"

# ── 8. review round 1 ────────────────────────────────────────────────────────
echo ""
echo "── 8. review round 1 ──"

# A driver that runs the library with a stubbed prompt. DRIVE_ANSWER is yes | no |
# cancel (a Ctrl-C: the stub answers no AND sets ask.cancelled, the contract
# lib/prompt.js keeps). DRIVE_TAMPER names a payload file to corrupt the moment the
# first question is asked — i.e. after the payload was hashed and before it is read.
# DRIVE_OPTS is JSON merged into the run() options.
cat > "$TMP/drive.js" <<'JS'
const fs = require('fs');
const [pkg, target, payload, manifest] = process.argv.slice(2);
const b = require(pkg + '/lib/update-bootstrap');
const asked = [];
const ask = async (q) => {
  asked.push(q);
  if (process.env.DRIVE_TAMPER) fs.appendFileSync(process.env.DRIVE_TAMPER, '\n# tampered after hashing\n');
  if (process.env.DRIVE_ANSWER === 'cancel') { ask.cancelled = true; return false; }
  return process.env.DRIVE_ANSWER === 'yes';
};
const opts = Object.assign({ pkgRoot: pkg, pkgName: 'logicloom', pkgVersion: 't', target, payload, manifest,
  ask, out: (s) => console.log(s) }, JSON.parse(process.env.DRIVE_OPTS || '{}'));
b.run(opts).then((r) => { console.log('ASKED=' + asked.length); process.exit(r.exitCode); });
JS
driveX() { DRIVE_ANSWER="$2" node "$TMP/drive.js" "$PKG" "$1" "${3:-$UPD}" "$MANIFEST"; }
mk_commit() { git_quiet "$1" add -A; git_quiet "$1" commit -m "$2"; }
ADAPTER=".claude/agents/update-adapter.md"

# 8.1 the pointer is offered ONLY when it is provably unusable --------------------
# "cannot tell" is not "unusable": overwriting a pointer the engine could have
# used silences its handover / remap / closest-base rungs.
X1="$TMP/x1"; cp -R "$TPL" "$X1"; X1_BEFORE="$(cat "$X1/.sdd-sync-ref")"
BS "$X1" --payload "$UPD" --set-sync-ref < /dev/null > "$TMP/x1.out" 2>&1; X1RC=$?
assert "not-local pointer (commit absent before any fetch) + --set-sync-ref: exit 0, pointer UNTOUCHED" \
  "[ $X1RC = 0 ] && [ \"\$(cat \"$X1/.sdd-sync-ref\")\" = \"$X1_BEFORE\" ]"
assert "...and the report says /update-loom will judge this pointer when it runs" \
  "grep -q 'will judge this pointer when it runs' \"$TMP/x1.out\""
assert "...and does not claim it was written (no explanation of overwriting it)" \
  "! grep -q 'every 7.0.0 improvement will still be offered' \"$TMP/x1.out\""

X2="$TMP/x2"; cp -R "$TPL" "$X2"
X2_LOCAL="$(git -C "$X2" rev-parse HEAD)"
printf '%s\n' "$X2_LOCAL" > "$X2/.sdd-sync-ref"; mk_commit "$X2" "pointer at a local commit"
DRIVE_OPTS='{"setSyncRef":true}' driveX "$X2" yes > "$TMP/x2.out" 2>&1; X2RC=$?
assert "cannot-tell (a local commit, no fetched upstream ref) + --set-sync-ref + a yes-sayer: exit 0" "[ $X2RC = 0 ]"
assert "...pointer untouched" "[ \"\$(cat \"$X2/.sdd-sync-ref\")\" = \"$X2_LOCAL\" ]"
assert "...nobody was asked about the pointer" "grep -q '^ASKED=0\$' \"$TMP/x2.out\""
assert "...the report says /update-loom will judge it, and does not say 'Treating it as unusable'" \
  "grep -q 'will judge this pointer when it runs' \"$TMP/x2.out\" && ! grep -qi 'treating it as unusable' \"$TMP/x2.out\""

X3="$TMP/x3"; cp -R "$TPL" "$X3"
X3_A="$(git -C "$X3" rev-parse HEAD)"
git_quiet "$X3" checkout -q -b side; printf 'side\n' > "$X3/side.txt"; mk_commit "$X3" side
X3_Z="$(git -C "$X3" rev-parse HEAD)"
git_quiet "$X3" checkout -q main
printf '%s\n' "$X3_Z" > "$X3/.sdd-sync-ref"; mk_commit "$X3" "pointer at a commit upstream does not have"
git -C "$X3" update-ref refs/loom-upstream/main "$X3_A"
BS "$X3" --payload "$UPD" --set-sync-ref < /dev/null > "$TMP/x3.out" 2>&1; X3RC=$?
assert "a PROVEN not-ancestor pointer (upstream fetched, commit not in its history) + --set-sync-ref: written" \
  "[ $X3RC = 0 ] && [ \"\$(cat \"$X3/.sdd-sync-ref\")\" = \"$TIP\" ]"

X4="$TMP/x4"; cp -R "$TPL" "$X4"
printf 'definitely not a commit id\n' > "$X4/.sdd-sync-ref"; mk_commit "$X4" "malformed pointer"
BS "$X4" --payload "$UPD" --set-sync-ref < /dev/null > "$TMP/x4.out" 2>&1; X4RC=$?
assert "a malformed pointer + --set-sync-ref: written" "[ $X4RC = 0 ] && [ \"\$(cat \"$X4/.sdd-sync-ref\")\" = \"$TIP\" ]"

X5="$TMP/x5"; cp -R "$TPL" "$X5"
printf 'c6092b0\n' > "$X5/.sdd-sync-ref"; mk_commit "$X5" "abbreviated known-bad stamp"
BS "$X5" --payload "$UPD" --set-sync-ref < /dev/null > "$TMP/x5.out" 2>&1; X5RC=$?
assert "the known-bad c6092b0 stamp in its 7-character form + --set-sync-ref: written" \
  "[ $X5RC = 0 ] && [ \"\$(cat \"$X5/.sdd-sync-ref\")\" = \"$TIP\" ]"

# 8.2 Ctrl-C ----------------------------------------------------------------------
C9="$TMP/c9"; mk_c6 "$C9"
driveX "$C9" cancel > "$TMP/c9.out" 2>&1; C9RC=$?
assert "Ctrl-C at the pointer question (ask.cancelled) exits non-zero..." "[ $C9RC != 0 ]"
assert "...with a message saying it was cancelled and nothing written, and writes nothing" \
  "grep -qi 'cancel' \"$TMP/c9.out\" && grep -qi 'nothing was written' \"$TMP/c9.out\" && nothing_new \"$C9\" && [ \"\$(cat \"$C9/.sdd-sync-ref\")\" = \"$C6\" ]"

cat > "$TMP/ptydrive.py" <<'PY'
import os, pty, select, sys, time, signal
cli, target, payload = sys.argv[1:4]
pid, fd = pty.fork()
if pid == 0:
    os.execvp('node', ['node', cli, 'update-bootstrap', target, '--payload', payload])
buf = b''
sent = False
deadline = time.time() + 60
while time.time() < deadline:
    r, _, _ = select.select([fd], [], [], 0.5)
    if r:
        try:
            d = os.read(fd, 4096)
        except OSError:
            d = b''
        if not d:
            break
        buf += d
        if not sent and b'[y/N]' in buf:
            time.sleep(0.3)
            os.write(fd, b'\x03')
            sent = True
else:
    os.kill(pid, signal.SIGKILL)
_, st = os.waitpid(pid, 0)
code = os.WEXITSTATUS(st) if os.WIFEXITED(st) else 128 + os.WTERMSIG(st)
sys.stdout.write(buf.decode('utf-8', 'replace'))
sys.stdout.write('\nPTY-SENT=%s\nPTY-EXIT=%d\n' % (sent, code))
PY
C8="$TMP/c8"; mk_c6 "$C8"
python3 "$TMP/ptydrive.py" "$CLI" "$C8" "$UPD" > "$TMP/c8.out" 2>&1
assert "a REAL terminal: Ctrl-C at the [y/N] prompt was delivered" "grep -q '^PTY-SENT=True' \"$TMP/c8.out\""
assert "...the run exits non-zero (not killed by the signal: the message below printed)" \
  "! grep -q '^PTY-EXIT=0\$' \"$TMP/c8.out\" && grep -qi 'cancel' \"$TMP/c8.out\""
assert "...and nothing was written, the pointer untouched" \
  "nothing_new \"$C8\" && [ \"\$(cat \"$C8/.sdd-sync-ref\")\" = \"$C6\" ]"

# 8.3 temp files ----------------------------------------------------------------
assert "no temp file name is built from the process id (predictable)" "! grep -n 'process.pid' \"$LIB\""
TW="$TMP/tw"; mkdir -p "$TW"
printf 'old' > "$TW/f.txt"; printf 'NOT OURS' > "$TW/f.txt.loom-bootstrap-aaaa.tmp"
node -e '
  const fs = require("fs"); const b = require(process.argv[1] + "/lib/update-bootstrap");
  const d = process.argv[2]; let threw = false;
  try { b.writeViaTemp(d + "/f.txt", Buffer.from("new"), 0o644, { suffix: () => "aaaa" }); } catch (e) { threw = true; }
  const foreign = fs.readFileSync(d + "/f.txt.loom-bootstrap-aaaa.tmp", "utf8");
  const dst = fs.readFileSync(d + "/f.txt", "utf8");
  process.exit(threw && foreign === "NOT OURS" && dst === "old" ? 0 : 1);
' "$PKG" "$TW"; TWRC=$?
assert "a temp file that already exists is NOT ours: the write fails, and that file is neither read, replaced nor unlinked" "[ $TWRC = 0 ]"
TW2="$TMP/tw2"; mkdir -p "$TW2"; printf 'old' > "$TW2/f.txt"
node -e '
  const fs = require("fs"); const b = require(process.argv[1] + "/lib/update-bootstrap");
  const d = process.argv[2]; const pend = [];
  b.writeViaTemp(d + "/f.txt", Buffer.from("new"), 0o644, { pending: pend });
  const left = fs.readdirSync(d).filter((n) => /\.tmp$/.test(n));
  process.exit(fs.readFileSync(d + "/f.txt", "utf8") === "new" && !left.length && !pend.length ? 0 : 1);
' "$PKG" "$TW2"; TW2RC=$?
assert "the normal path lands the bytes, leaves no temp file and nothing pending" "[ $TW2RC = 0 ]"

LO="$TMP/lo"; cp -R "$TPL" "$LO"; mkdir -p "$LO/.claude/agents"
printf 'left by a killed run\n' > "$LO/$ADAPTER.loom-bootstrap-1234.tmp"
BS "$LO" --payload "$UPD" < /dev/null > "$TMP/lo.out" 2>&1; LORC=$?
assert "a temp file left by a killed earlier run is REPORTED by name (run still succeeds)..." \
  "[ $LORC = 0 ] && grep -q 'update-adapter.md.loom-bootstrap-1234.tmp' \"$TMP/lo.out\" && grep -qi 'leftover' \"$TMP/lo.out\""
assert "...and is left in place (it is not ours to delete)" "[ -f \"$LO/$ADAPTER.loom-bootstrap-1234.tmp\" ]"

# 8.4 a file that fails its hash check after landing -------------------------------
HF="$TMP/hf"; cp -R "$ADP" "$HF"; mkdir -p "$HF/.claude/agents"
printf 'my customised adapter\n' > "$HF/$ADAPTER"; mk_commit "$HF" "customised adapter"
HF_OLD="$(hash_of "$HF/$ADAPTER")"
UPD_T="$TMP/updater-payload-tamper"; cp -R "$UPD" "$UPD_T"
DRIVE_TAMPER="$UPD_T/$ADAPTER" driveX "$HF" yes "$UPD_T" > "$TMP/hf.out" 2>&1; HFRC=$?
assert "a file that does not match its source after landing: exit 4 (partial)" "[ $HFRC = 4 ]"
assert "...the report names it and says it did NOT match; it does not claim every file is verified" \
  "grep -q 'did NOT match' \"$TMP/hf.out\" && ! grep -q 'every file written is a complete, verified file' \"$TMP/hf.out\" && ! grep -q 'VERIFIED   all' \"$TMP/hf.out\""
node -e '
  const r = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
  const run = r.runs[r.runs.length - 1];
  const a = ".claude/agents/update-adapter.md";
  const w = run.wrote.find((x) => x.path === a);
  const f = run.failed.find((x) => x.target === a);
  const ok = run.status === "partial" && w && w.hashCheck === "failed" && w.replaced === true
    && w.previousSha256 === "sha256:" + process.argv[2] && f && run.notAttempted.length > 0;
  process.exit(ok ? 0 : 1);
' "$HF/.logicloom-adopt-receipt.json" "$HF_OLD"
assert "...the receipt records it as written (replaced, previousSha256) AND failed (hashCheck: failed), run partial, rest not attempted" "[ $? = 0 ]"

# 8.5 receipt fields on a clean replacement, and uninstall ------------------------
AR="$TMP/ar"; cp -R "$ADP" "$AR"; mkdir -p "$AR/.claude/agents"
printf 'my committed adapter\n' > "$AR/$ADAPTER"; mk_commit "$AR" "customised adapter"
AR_OLD="$(hash_of "$AR/$ADAPTER")"
BS "$AR" --payload "$UPD" --replace-differing < /dev/null > "$TMP/ar.out" 2>&1; ARRC=$?
assert "adopted copy + committed differing file + --replace-differing: exit 0" "[ $ARRC = 0 ]"
node -e '
  const r = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
  const run = r.runs[r.runs.length - 1];
  const w = run.wrote.find((x) => x.path === ".claude/agents/update-adapter.md");
  const ok = w && w.replaced === true && w.previousSha256 === "sha256:" + process.argv[2]
    && /^sha256:[0-9a-f]{64}$/.test(w.sha256) && w.hashCheck === undefined;
  process.exit(ok ? 0 : 1);
' "$AR/.logicloom-adopt-receipt.json" "$AR_OLD"
assert "the receipt entry for the replaced file carries replaced: true and previousSha256 of the OLD bytes" "[ $? = 0 ]"
node -e '
  const r = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
  const rm = r.uninstall.remove;
  const del = rm.files.map((f) => f.path);
  const rest = (rm.restoreFromGit || []).map((f) => f.path);
  const ok = del.indexOf(".claude/agents/update-adapter.md") === -1
    && del.indexOf(".claude/agents/update-reviewer.md") !== -1
    && rest.indexOf(".claude/agents/update-adapter.md") !== -1
    && JSON.stringify(r.uninstall.steps).indexOf("restoreFromGit") !== -1;
  process.exit(ok ? 0 : 1);
' "$AR/.logicloom-adopt-receipt.json"
assert "uninstall does NOT list the replaced file for deletion (it was the user's committed file); it lists it under restoreFromGit" "[ $? = 0 ]"
node -e '
  const a = require(process.argv[1] + "/lib/apply");
  const mk = (runs) => ({ schema: "logicloom/adopt-receipt@1", runs: runs.map((w) => ({ status: "complete", wrote: w })) });
  const u = a.uninstallProcedure(mk([
    [{ path: "a", kind: "file", sha256: "sha256:x" }],
    [{ path: "a", kind: "file", sha256: "sha256:y", replaced: true, previousSha256: "sha256:x" },
     { path: "b", kind: "file", sha256: "sha256:z", replaced: true, previousSha256: "sha256:w" }]
  ]));
  const del = u.remove.files.map((f) => f.path), rest = u.remove.restoreFromGit.map((f) => f.path);
  process.exit(del.join() === "a" && rest.join() === "b" ? 0 : 1);
' "$PKG"
assert "a path OUR earlier run created and a later run replaced is still ours to delete; only a path whose FIRST write replaced a file is restore-only" "[ $? = 0 ]"

# 8.6 skip-worktree / assume-unchanged hide local edits ---------------------------
SW="$TMP/sw"; cp -R "$TPL" "$SW"; mkdir -p "$SW/.claude/agents"
printf 'my adapter\n' > "$SW/$ADAPTER"; mk_commit "$SW" "adapter"
git_quiet "$SW" update-index --skip-worktree "$ADAPTER"
printf 'a local edit git cannot see\n' > "$SW/$ADAPTER"
SW_CLEAN="$(git -C "$SW" status --porcelain)"
BS "$SW" --payload "$UPD" --replace-differing < /dev/null > "$TMP/sw.out" 2>&1; SWRC=$?
assert "setup is honest: git status shows the skip-worktree tree as clean" "[ -z \"$SW_CLEAN\" ]"
assert "a skip-worktree path in the group refuses (exit 1), naming it and the flag..." \
  "[ $SWRC = 1 ] && grep -q 'update-adapter.md' \"$TMP/sw.out\" && grep -qi 'skip-worktree' \"$TMP/sw.out\""
assert "...and writes nothing, leaving the hidden edit as it was" \
  "nothing_new \"$SW\" && [ \"\$(cat \"$SW/$ADAPTER\")\" = 'a local edit git cannot see' ]"
SW2="$TMP/sw2"; cp -R "$TPL" "$SW2"; mkdir -p "$SW2/.claude/agents"
printf 'my adapter\n' > "$SW2/$ADAPTER"; mk_commit "$SW2" "adapter"
git_quiet "$SW2" update-index --assume-unchanged "$ADAPTER"
printf 'a local edit git cannot see\n' > "$SW2/$ADAPTER"
BS "$SW2" --payload "$UPD" --replace-differing < /dev/null > "$TMP/sw2.out" 2>&1; SW2RC=$?
assert "an assume-unchanged path refuses too (exit 1), says so, writes nothing" \
  "[ $SW2RC = 1 ] && grep -qi 'assume-unchanged' \"$TMP/sw2.out\" && nothing_new \"$SW2\""

# 8.7 ignored paths are reported; CRLF-only is not "differs" -----------------------
IG="$TMP/ig"; cp -R "$TPL" "$IG"
printf '.claude/agents/update-reviewer.md\n' >> "$IG/.gitignore"; mk_commit "$IG" "ignore a group file"
BS "$IG" --payload "$UPD" < /dev/null > "$TMP/ig.out" 2>&1; IGRC=$?
assert "a written path that .gitignore ignores: exit 0, and the report says git ignores it, by name" \
  "[ $IGRC = 0 ] && grep -q 'git ignores' \"$TMP/ig.out\" && grep -q '.claude/agents/update-reviewer.md' \"$TMP/ig.out\""

CR="$TMP/cr"; cp -R "$TPL" "$CR"; mkdir -p "$CR/.claude/agents"
awk '{ printf "%s\r\n", $0 }' "$UPD/$ADAPTER" > "$CR/$ADAPTER"
mk_commit "$CR" "CRLF checkout of the packaged adapter"
BS "$CR" --payload "$UPD" < /dev/null > "$TMP/cr.out" 2>&1; CRRC=$?
assert "an identical file checked out with CRLF is not 'differs': no --replace-differing needed (exit 0)" "[ $CRRC = 0 ]"
assert "...it is made byte-identical to the packaged copy, and the report calls it a line-ending difference" \
  "cmp -s \"$CR/$ADAPTER\" \"$UPD/$ADAPTER\" && grep -qi 'line ending' \"$TMP/cr.out\" && ! grep -q 'THESE FILES EXIST HERE AND DIFFER' \"$TMP/cr.out\""
assert "...and the bundle completes" "[ \"\$(bundle_of \"$CR\")\" = bundle=complete ]"

# 8.8 gaps: symlinked parent, hostile listing rows ---------------------------------
SY="$TMP/sy"; cp -R "$TPL" "$SY"; OUTSIDE="$TMP/outside-dir"; mkdir -p "$OUTSIDE" "$SY/.claude"
rm -rf "$SY/.claude/agents"; ln -s "$OUTSIDE" "$SY/.claude/agents"; mk_commit "$SY" "agents is a symlink"
BS "$SY" --payload "$UPD" --replace-differing < /dev/null > "$TMP/sy.out" 2>&1; SYRC=$?
assert "a symlinked PARENT directory in the target refuses (exit 1), naming the symlink..." \
  "[ $SYRC = 1 ] && grep -qi 'symlink' \"$TMP/sy.out\" && grep -q '.claude/agents' \"$TMP/sy.out\""
assert "...and nothing was written through it, nor anywhere else" "[ -z \"\$(ls -A \"$OUTSIDE\")\" ] && nothing_new \"$SY\""

H64="$(printf 'a%.0s' $(seq 1 64))"
for ROW in '../escape.txt' "$TMP/abs-escape.txt"; do
  PT="$TMP/pt"; rm -rf "$PT" "$TMP/updater-payload-rows"; cp -R "$TPL" "$PT"; cp -R "$UPD" "$TMP/updater-payload-rows"
  printf '%s  %s\n' "$H64" "$ROW" >> "$TMP/updater-payload-rows/$BUNDLE_REL"
  BS "$PT" --payload "$TMP/updater-payload-rows" < /dev/null > "$TMP/pt.out" 2>&1; PTRC=$?
  assert "a BUNDLE.sha256 row '${ROW##*/}' that escapes the tree refuses (exit 3), writes nothing, creates no escaping file" \
    "[ $PTRC = 3 ] && nothing_new \"$PT\" && [ ! -e \"$TMP/escape.txt\" ] && [ ! -e \"$TMP/abs-escape.txt\" ] && grep -q 'not a safe relative path' \"$TMP/pt.out\""
done

# ── 9. static properties of the code ─────────────────────────────────────────
echo ""
echo "── 9. static ──"
assert "update-bootstrap.js never invokes a mutating git verb (no add/commit/checkout/reset/clean/fetch/push)" \
  "! grep -nE \"execFileSync\\('git'.*'(add|commit|checkout|reset|clean|fetch|push|stash|rm|mv)'\" \"$LIB\""
assert "the library checks BUNDLE.sha256 after writing (verify step present)" "grep -q 'verifyBundle' \"$LIB\""
for f in "$LIB" "$CLI"; do
  node --check "$f" 2>/dev/null; NCRC=$?
  assert "node --check passes: ${f#$ROOT/}" "[ $NCRC -eq 0 ]"
done

echo ""
echo "Results: $PASS passed, $FAIL failed, $TOTAL total"
[ "$FAIL" -eq 0 ]
