'use strict';
// update-bootstrap.js — `npx logicloom update-bootstrap`: install exactly the
// updater bundle so /update-loom can run.
//
// WHO THIS IS FOR (design §3.3, §11 decision 2)
// -----------------------------------------------------------------------------
// A copy whose old /update-framework cannot deliver the new updater: a missing
// or unreachable .sdd-sync-ref (the `c6092b0` stamp the v6.3.0 / v6.4.1 / v6.5.0
// tag clones carry, or a deleted file). The old updater never offers the engine
// to them, so the engine has to arrive another way. This is that way. It is the
// scripted form of the manual repair in KNOWN_ISSUES.md.
//
// WHAT IT DOES, AND THE LIMITS THAT MAKE IT SAFE TO RUN
// -----------------------------------------------------------------------------
//  * It copies the files of the `updater` payload group and NOTHING else. The
//    group is derived from BUNDLE.sha256 (see payload-manifest.txt, "PAYLOAD
//    GROUPS"), so it cannot drift from the bundle the engine verifies.
//  * It works in both channels. A template clone is a git repo with the same
//    paths, so the copy is identical; the difference is bookkeeping. An adopted
//    install has a receipt, and this run is appended to it. A template clone has
//    none, and none is created.
//  * It bypasses the already-adopted refusal (preconditions.js) by never
//    consulting preconditions at all. It is a different operation: adopt asks
//    "may I install the harness here?" and this asks "may I put the updater
//    here?". Plain `init` is unchanged and still refuses.
//  * It refuses a dirty tree. Tracked changes anywhere refuse, and so does an
//    uncommitted file sitting where it would write. Committed history is the
//    undo for everything it does.
//  * It refuses to replace a file that exists and differs, unless the user
//    confirms — a prompt, or --replace-differing — and it shows which files.
//    This is the one departure from fsops.js's "never overwrite": init has no
//    business replacing files, but a bootstrap that leaves an OLD update-loom.sh
//    in place leaves the user stuck on the old engine. Replacement is atomic
//    (temp file + rename), per-file, and only after confirmation.
//  * Symlinks are never written through or replaced. A path whose parent is a
//    symlink, or whose own entry is not a regular file, refuses the whole run.
//  * A tracked path flagged skip-worktree or assume-unchanged refuses the run: a
//    clean `git status` says nothing about a file git is told not to look at. A
//    file identical to ours except for CR characters (a CRLF checkout) is not
//    "differing"; it is rewritten without asking. A file that lands but fails its
//    hash is recorded in the receipt (written AND failed) and never reported as
//    verified. A Ctrl-C at a question is a no and ends the run (exit 130) before
//    anything is written. Temp files carry a random suffix and only a temp file
//    this process created is ever unlinked; an interrupted run's leftovers are
//    reported by name, not removed.
//  * After writing it re-verifies every member against the installed
//    BUNDLE.sha256, the same check the engine's --status makes.
//  * .sdd-sync-ref is the only path outside the group it ever writes, and only
//    when it is PROVABLY unusable (missing, malformed, a commit that is not part
//    of a fetched upstream's history, or the known-bad c6092b0 stamp) and the
//    user has been told what that means and said yes (a prompt, or
//    --set-sync-ref in a non-interactive run). "Cannot tell" is not "unusable":
//    a pointer naming a commit this copy has not fetched yet, or checked with no
//    upstream fetched, is left untouched for /update-loom to judge — writing the
//    tip over it would silence the engine's handover / remap / closest-base
//    rungs. --set-sync-ref does not override that rule.
//  * It commits nothing and runs nothing else. Its git use is read-only
//    (git-ro.js, plus one fixed `merge-base --is-ancestor` below).
//
// Node, CommonJS, no dependencies.

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { execFileSync } = require('node:child_process');

const planLib = require('./plan');
const manifestLib = require('./manifest');
const detectLib = require('./detect');
const fsops = require('./fsops');
const gitro = require('./git-ro');
const receiptLib = require('./receipt');
const applyLib = require('./apply');

const GROUP = 'updater';
const SYNC_REF = '.sdd-sync-ref';
const UPSTREAM_REF = 'refs/loom-upstream/main';
const HEX64 = /^[0-9a-fA-F]{64}$/;
const HEX40 = /^[0-9a-f]{40}$/;
// The stamp the v6.3.0 / v6.4.1 / v6.5.0 tag clones carry (KNOWN_ISSUES.md,
// "`.sdd-sync-ref` is `c6092b0…`"). It is not part of upstream main's history, so
// it is unusable by name even where the repository cannot prove it.
const KNOWN_BAD_STAMP = 'c6092b0862562f306769ce742be5665fa0827c10';
// The states in which the tip may be written over the pointer. Everything else
// ('reachable', 'odd', 'not-local', 'cannot-tell') leaves the file untouched.
const OFFER_STATES = ['missing', 'malformed', 'not-ancestor', 'known-bad'];
const TMP_INFIX = '.loom-bootstrap-';
const TMP_NAME = /\.loom-bootstrap-[0-9a-f]+\.tmp$/;

// ── the group ────────────────────────────────────────────────────────────────

function sha256Hex(buf) { return crypto.createHash('sha256').update(buf).digest('hex'); }

function safeRel(p) {
  if (typeof p !== 'string' || !p.length) return false;
  if (p.charAt(0) === '/' || p.indexOf('\\') !== -1 || p.indexOf('\0') !== -1) return false;
  const parts = p.split('/');
  for (const part of parts) if (part === '' || part === '.' || part === '..') return false;
  return true;
}

// Parse a `<sha256>  <path>` listing the way the engine's bundle_status does
// (CRLF tolerated, a leading `*` binary marker tolerated), but STRICT about lines
// that do not parse: the engine skips them, a payload with one is a defect.
function parseListing(text) {
  const rows = [];
  const bad = [];
  const lines = String(text).split('\n');
  for (let i = 0; i < lines.length; i++) {
    const l = lines[i].replace(/\r$/, '');
    if (l.trim() === '' || l.trim().charAt(0) === '#') continue;
    const m = /^([0-9a-fA-F]{64}) +\*?(.+)$/.exec(l);
    if (!m) { bad.push({ lineNo: i + 1, line: l }); continue; }
    rows.push({ hash: m[1].toLowerCase(), rel: m[2] });
  }
  return { rows, bad };
}

function isCovered(manifest, rel) {
  const included = manifest.includes.some((e) => manifestLib.globToRegExp(e.path).test(rel));
  return included && !manifestLib.isExcluded(manifest, rel, false);
}

// Resolve a manifest `#@group` into members, validated against the payload.
// Returns { members: [{rel, srcAbs, sha, mode}], bundleRel } or { error, kind }.
// Validation is all-or-nothing and happens before the target repo is read.
function resolveGroup(opts) {
  const manifest = opts.manifest;
  const payloadRoot = opts.payloadRoot;
  const name = opts.group || GROUP;
  const decl = (manifest.groups || []).filter((g) => g.name === name)[0];
  if (!decl) return { error: `payload-manifest.txt declares no '#@group ${name} ::' directive`, kind: 'payload' };
  if (!safeRel(decl.bundle)) return { error: `group '${name}' names an unsafe bundle path '${decl.bundle}'`, kind: 'payload' };

  const bundleAbs = path.join(payloadRoot, decl.bundle);
  let text;
  try { text = fs.readFileSync(bundleAbs, 'utf8'); }
  catch (e) { return { error: `the payload has no ${decl.bundle} (looked in ${payloadRoot})`, kind: 'payload' }; }
  const listing = parseListing(text);
  if (listing.bad.length) {
    return { error: `${decl.bundle} line ${listing.bad[0].lineNo} is not '<sha256>  <path>': "${listing.bad[0].line}"`, kind: 'payload' };
  }
  if (!listing.rows.length) return { error: `${decl.bundle} lists no files`, kind: 'payload' };

  const seen = Object.create(null);
  const members = [];
  const problems = [];
  const add = (rel, wantHash) => {
    if (seen[rel]) return;
    seen[rel] = true;
    if (!safeRel(rel)) { problems.push(`${rel}: not a safe relative path`); return; }
    if (fsops.isSecretShaped(rel)) { problems.push(`${rel}: secret-shaped filename; refusing to copy it`); return; }
    if (!isCovered(manifest, rel)) { problems.push(`${rel}: not covered by an include: row (or removed by an exclude: row) in payload-manifest.txt, so this package does not ship it`); return; }
    if (manifest.merges.some((m) => m.path === rel)) { problems.push(`${rel}: is a merge target; update-bootstrap never replaces one`); return; }
    const srcAbs = path.join(payloadRoot, rel);
    let st;
    try { st = fs.lstatSync(srcAbs); } catch (e) { problems.push(`${rel}: listed in ${decl.bundle} but missing from the payload`); return; }
    if (!st.isFile()) { problems.push(`${rel}: in the payload it is not a regular file`); return; }
    const sha = sha256Hex(fs.readFileSync(srcAbs));
    if (wantHash && sha !== wantHash) { problems.push(`${rel}: the payload's copy does not match its hash in ${decl.bundle} (the package and the listing disagree)`); return; }
    members.push({ rel, srcAbs, sha, mode: st.mode & 0o777 });
  };
  for (const r of listing.rows) add(r.rel, r.hash);
  // The listing does not hash itself, so it carries no expected hash. It is
  // written LAST (members order) so an interrupted run reads as bundle=absent
  // (the old procedure still works) rather than a half-verified bundle.
  const listingIdx = members.findIndex((m) => m.rel === decl.bundle);
  add(decl.bundle, null);
  if (listingIdx !== -1) {
    const [li] = members.splice(listingIdx, 1); members.push(li);
  }
  if (problems.length) return { error: 'payload defect:\n    - ' + problems.join('\n    - '), kind: 'payload' };
  return { members, bundleRel: decl.bundle, declLine: decl.lineNo };
}

// ── the update pointer ───────────────────────────────────────────────────────

// Reachability is judged against the upstream ref a previous fetch left, if any.
// This module never fetches (that is the engine's job). Without that ref the
// answer is "cannot tell", and the caller leaves the pointer alone.
//
// Tri-state, because the difference matters: `merge-base --is-ancestor` exits 0
// (is an ancestor), 1 (is NOT — the only proof a pointer is off upstream's
// history) and anything else is an error (a timeout, a damaged object database,
// a ref that does not resolve). An error is "cannot tell" (null), never "no".
function isAncestor(root, a, b) {
  try {
    execFileSync('git', ['-C', root, 'merge-base', '--is-ancestor', a, b], {
      stdio: 'ignore', timeout: 30000,
      env: Object.assign({}, process.env, { GIT_OPTIONAL_LOCKS: '0', GIT_TERMINAL_PROMPT: '0' })
    });
    return true;
  } catch (e) {
    return (e && e.status === 1 && !e.signal) ? false : null;
  }
}

function syncRefState(root) {
  const abs = path.join(root, SYNC_REF);
  const kind = detectLib.statKind(abs);
  if (kind === 'absent') return { kind: 'missing', value: '' };
  if (kind !== 'file') return { kind: 'odd', value: '' };
  const value = String(fs.readFileSync(abs, 'utf8')).replace(/\s+/g, '');
  if (!value) return { kind: 'missing', value: '' };
  if (!/^[0-9a-fA-F]{7,40}$/.test(value)) return { kind: 'malformed', value };
  const lower = value.toLowerCase();
  const full = gitro.tryLine(root, ['rev-parse', '-q', '--verify', value + '^{commit}']);
  // The known-bad stamp, by its full id or by an abbreviation that is not the
  // name of some OTHER commit this repository holds.
  if (lower === KNOWN_BAD_STAMP || (lower.length < 40 && KNOWN_BAD_STAMP.indexOf(lower) === 0 && (!full || full === KNOWN_BAD_STAMP))) {
    return { kind: 'known-bad', value };
  }
  if (!full) return { kind: 'not-local', value };
  const up = gitro.tryLine(root, ['rev-parse', '-q', '--verify', UPSTREAM_REF + '^{commit}']);
  if (!up) return { kind: 'cannot-tell', value, full };
  const anc = isAncestor(root, full, up);
  if (anc === true) return { kind: 'reachable', value, full };
  if (anc === false) return { kind: 'not-ancestor', value, full };
  return { kind: 'cannot-tell', value, full };
}

const POINTER_STATE_TEXT = {
  'missing': 'There is no .sdd-sync-ref in this copy.',
  'malformed': 'Your .sdd-sync-ref does not hold a commit id.',
  'odd': 'Your .sdd-sync-ref is not a plain file.',
  'known-bad': 'Your .sdd-sync-ref holds the c6092b0 stamp the v6.3.0, v6.4.1 and v6.5.0 tag clones carry. That commit is not part of upstream\'s history.',
  'not-ancestor': 'Your .sdd-sync-ref names a commit that is not part of upstream\'s history (checked against the upstream this copy has already fetched).',
  'not-local': 'Your .sdd-sync-ref names a commit this repository does not have yet. /update-loom fetches upstream first and the commit may arrive with it, so this is not proof the pointer is unusable.',
  'cannot-tell': 'Your .sdd-sync-ref names a commit this repository has, but this copy has not fetched upstream yet (or the check could not run), so there is nothing to prove it against from here. (Fetching is /update-loom\'s job, not this command\'s.)'
};

// ── the target repository ────────────────────────────────────────────────────

function readStatus(root) {
  const r = gitro.run(root, ['status', '--porcelain', '-z', '--untracked-files=normal']);
  if (!r.ok) return null;
  const toks = String(r.stdout).split('\0');
  const tracked = [];
  for (let i = 0; i < toks.length; i++) {
    const t = toks[i];
    if (t.length < 4) continue;
    const x = t.charAt(0), y = t.charAt(1);
    const p = t.slice(3);
    if (x === 'R' || x === 'C') i += 1; // the next token is the original path
    if (x === '?' && y === '?') continue;
    if (x === '!' && y === '!') continue;
    // The receipt is this tool's own bookkeeping and a run appends to it, so a
    // previous run's uncommitted append must not block the next one.
    if (p === receiptLib.RECEIPT_NAME) continue;
    tracked.push(p);
  }
  return { trackedChanges: tracked };
}

function parentsRefusal(rootReal, rel) {
  // Every directory between the root and the file must be a real directory or
  // absent. A symlink anywhere in the chain would let a write land elsewhere.
  const parts = rel.split('/');
  let cur = rootReal;
  for (let i = 0; i < parts.length - 1; i++) {
    cur = path.join(cur, parts[i]);
    const k = detectLib.statKind(cur);
    if (k === 'absent') return null;
    if (k !== 'dir') return `${parts.slice(0, i + 1).join('/')} is ${k === 'symlink' ? 'a symlink' : 'not a directory'}, so ${rel} cannot be written under it`;
  }
  return null;
}

// An index flag that hides local edits from `git status`. `ls-files -v` tags a
// path 'H' when it is an ordinary tracked file, 'S' for skip-worktree, and the
// lowercase of its tag for assume-unchanged ('h', or 's' for both). Returns a map
// of rel path -> description for every flagged path, or null when git failed
// (the caller refuses: not knowing is not "fine").
function hiddenFlags(root, rels) {
  const r = gitro.run(root, ['ls-files', '-v', '-z', '--'].concat(rels));
  if (!r.ok) return null;
  const out = Object.create(null);
  for (const tok of String(r.stdout).split('\0')) {
    if (tok.length < 3) continue;
    const tag = tok.charAt(0), rel = tok.slice(2);
    if (tag === 'S') out[rel] = 'skip-worktree';
    else if (tag === 's') out[rel] = 'skip-worktree and assume-unchanged';
    else if (tag !== tag.toUpperCase()) out[rel] = 'assume-unchanged';
  }
  return out;
}

// Does `haveBuf` equal the packaged file once CR is ignored (CRLF vs LF)?
function eolOnly(haveBuf, srcAbs) {
  if (haveBuf.indexOf(0x0d) === -1) return false;
  let want;
  try { want = fs.readFileSync(srcAbs); } catch (e) { return false; }
  const norm = (b) => Buffer.from(b.toString('latin1').replace(/\r\n/g, '\n'), 'latin1');
  return norm(haveBuf).equals(norm(want));
}

// Of `rels`, the ones git ignores (untracked and matched by an ignore rule). Run
// AFTER writing: an ignored path that does not exist yet cannot be asked about.
function ignoredAmong(root, rels) {
  if (!rels.length) return [];
  const r = gitro.run(root, ['ls-files', '--others', '--ignored', '--exclude-standard', '-z', '--'].concat(rels));
  if (!r.ok) return [];
  return String(r.stdout).split('\0').filter((x) => x.length);
}

// Temporary files an earlier run left behind (it was killed between creating
// one and renaming it into place). Reported, never removed: this run did not
// create them.
function findStaleTemps(rootReal, rels) {
  const dirs = Object.create(null);
  for (const rel of rels) {
    const i = rel.lastIndexOf('/');
    dirs[i === -1 ? '' : rel.slice(0, i)] = true;
  }
  const found = [];
  for (const d of Object.keys(dirs).sort()) {
    const abs = d ? path.join(rootReal, d) : rootReal;
    if (detectLib.statKind(abs) !== 'dir') continue;
    let names;
    try { names = fs.readdirSync(abs); } catch (e) { continue; }
    for (const n of names.sort()) if (TMP_NAME.test(n)) found.push(d ? d + '/' + n : n);
  }
  return found;
}

// Replace `dst` with `data` atomically: write a temp file beside it, rename it
// over. The temp name has a RANDOM suffix and is opened with 'wx', so this
// process only ever deletes a file it created itself, after its own open
// succeeded — a name that already exists (a stale file, or a planted one) is
// somebody else's, is never read, written or unlinked, and a new name is tried.
// Whatever cannot be removed after a failure stays in opts.pending so the report
// can name it. `opts.suffix` is the name generator (tests inject a constant).
function writeViaTemp(dst, data, mode, opts) {
  const o = opts || {};
  const suffix = o.suffix || (() => crypto.randomBytes(8).toString('hex'));
  let tmp = null;
  let fd = null;
  for (let i = 0; i < 8 && fd === null; i++) {
    const cand = dst + TMP_INFIX + suffix() + '.tmp';
    try { fd = fs.openSync(cand, 'wx', mode === undefined ? 0o666 : mode); tmp = cand; }
    catch (e) { if (!e || e.code !== 'EEXIST') throw e; }
  }
  if (fd === null) throw new Error(`could not create a temporary file beside ${path.basename(dst)} (every candidate name already exists; those files are not touched)`);
  if (o.pending) o.pending.push(tmp);
  const forget = () => { if (o.pending) { const i = o.pending.indexOf(tmp); if (i !== -1) o.pending.splice(i, 1); } };
  try {
    try { fs.writeFileSync(fd, data); } finally { fs.closeSync(fd); }
    if (mode !== undefined) { try { fs.chmodSync(tmp, mode); } catch (e) { /* best effort */ } }
    fs.renameSync(tmp, dst);
  } catch (e) {
    try { fs.unlinkSync(tmp); forget(); } catch (e2) { /* stays pending: reported by name */ }
    throw e;
  }
  forget();
}

// ── the run ──────────────────────────────────────────────────────────────────

async function run(opts) {
  const lines = [];
  const out = opts.out || ((s) => process.stdout.write(s + '\n'));
  const p = (s) => { lines.push(s); out(s === undefined ? '' : s); };
  const done = (exitCode, extra) => Object.assign({ exitCode, report: lines.join('\n') }, extra || {});

  const root = path.resolve(opts.target);
  const ask = typeof opts.ask === 'function' ? opts.ask : null;

  p('  logicloom update-bootstrap — install the updater so /update-loom can run');
  p('');

  // ── 1. the payload and the group (nothing about the target has been read) ──
  const payload = planLib.resolvePayloadRoot(opts.pkgRoot, opts.payload);
  const manifestPath = opts.manifest || path.join(opts.pkgRoot, 'payload-manifest.txt');
  let manifest;
  try { manifest = manifestLib.load(manifestPath); }
  catch (e) { p(`  REFUSED — the payload manifest is unreadable at ${manifestPath}: ${e && e.message}`); p('  Nothing was written.'); return done(3); }
  if (manifest.errors.length) {
    p(`  REFUSED — payload-manifest.txt:${manifest.errors[0].lineNo} ${manifest.errors[0].error}`);
    p('  Nothing was written.');
    return done(3);
  }
  const group = resolveGroup({ manifest, payloadRoot: payload.root, group: GROUP });
  if (group.error) {
    p(`  REFUSED — ${group.error}`);
    p('  Nothing was written.');
    return done(3);
  }
  p(`  payload              : ${payload.source} (${payload.root})`);
  p(`  updater group        : ${group.members.length} files, derived from ${group.bundleRel}`);

  // ── 2. the target is a git repository, at its top level, with a commit ─────
  let rootReal;
  try { rootReal = fs.realpathSync(root); if (!fs.statSync(rootReal).isDirectory()) throw new Error('x'); }
  catch (e) { p(`  REFUSED — ${root} is not a readable directory. Nothing was written.`); return done(1); }
  let top = null;
  try { top = gitro.tryLine(rootReal, ['rev-parse', '--show-toplevel']); }
  catch (e) { p(`  REFUSED — git is not available: ${e && e.message}. Nothing was written.`); return done(3); }
  if (!top) { p(`  REFUSED — ${rootReal} is not inside a git repository. The updater works from git history, so there is nothing to do here. Nothing was written.`); return done(1); }
  let topReal = top; try { topReal = fs.realpathSync(top); } catch (e) { /* keep */ }
  if (topReal !== rootReal) {
    p(`  REFUSED — ${rootReal} is inside a repository whose top level is ${topReal}. Run this from the top level. Nothing was written.`);
    return done(1);
  }
  if (!gitro.tryLine(rootReal, ['rev-parse', '-q', '--verify', 'HEAD^{commit}'])) {
    p('  REFUSED — this repository has no commits yet. Commit first so this change can be reviewed and undone. Nothing was written.');
    return done(1);
  }
  const gitDir = gitro.tryLine(rootReal, ['rev-parse', '--absolute-git-dir']);
  if (gitDir) {
    for (const f of ['MERGE_HEAD', 'REBASE_HEAD', 'CHERRY_PICK_HEAD', 'REVERT_HEAD', 'rebase-merge', 'rebase-apply']) {
      if (detectLib.statKind(path.join(gitDir, f)) !== 'absent') {
        p(`  REFUSED — a merge, rebase, cherry-pick or revert is unfinished here (${f}). Finish or abort it first. Nothing was written.`);
        return done(1);
      }
    }
  }

  // ── 3. the channel ─────────────────────────────────────────────────────────
  const rcPath = receiptLib.receiptPath(rootReal);
  const rcKind = detectLib.statKind(rcPath);
  let receipt = null;
  if (rcKind !== 'absent') {
    receipt = rcKind === 'file' ? receiptLib.readReceipt(rootReal) : null;
    if (!receipt) {
      p(`  REFUSED — ${receiptLib.RECEIPT_NAME} exists but is not a LogicLoom install receipt this tool can read.`);
      p('  It will not guess which kind of copy this is, and it will not overwrite the file. Move it aside yourself, or repair it, and run again.');
      p('  Nothing was written.');
      return done(1);
    }
  }
  const channel = receipt ? 'adopted' : 'template';
  p(`  install type         : ${channel === 'adopted' ? 'adopted (npx logicloom init receipt found; this run will be recorded in it)' : 'template clone (no install receipt; none will be written)'}`);

  // ── 4. a clean tree ────────────────────────────────────────────────────────
  const st = readStatus(rootReal);
  if (!st) { p('  REFUSED — `git status` failed in this repository (a damaged or locked index?). Nothing was written.'); return done(1); }
  if (st.trackedChanges.length) {
    p(`  REFUSED — the working tree has uncommitted changes (${st.trackedChanges.length}): ${st.trackedChanges.slice(0, 5).join(', ')}${st.trackedChanges.length > 5 ? ', …' : ''}`);
    p('  Commit or stash them first. This command commits nothing, so your changes and its changes would otherwise mix in one diff.');
    p('  Nothing was written.');
    return done(1);
  }

  // ── 5. what each member would do ───────────────────────────────────────────
  // A tracked path carrying skip-worktree or assume-unchanged is one `git status`
  // cannot see edits to, so the clean-tree check above says nothing about it. Ask
  // the index directly, for every path this run could touch.
  const hidden = hiddenFlags(rootReal, group.members.map((m) => m.rel).concat([SYNC_REF]));
  if (!hidden) {
    p('  REFUSED — `git ls-files -v` failed in this repository, so it cannot be checked whether local edits are hidden from git. Nothing was written.');
    return done(1);
  }
  const plan = [];
  const hardProblems = [];
  const uncommitted = [];
  for (const m of group.members) {
    const dst = path.join(rootReal, m.rel);
    const pr = parentsRefusal(rootReal, m.rel);
    if (pr) { hardProblems.push(pr); continue; }
    if (hidden[m.rel]) {
      hardProblems.push(`${m.rel} is marked ${hidden[m.rel]} in git's index, so git cannot see local edits to it and a clean \`git status\` proves nothing about it. ` +
        'Clear the flag (`git update-index --no-skip-worktree -- <path>` / `--no-assume-unchanged -- <path>`), look at `git status`, and run again');
      continue;
    }
    const kind = detectLib.statKind(dst);
    if (kind === 'absent') { plan.push(Object.assign({ action: 'create', dst }, m)); continue; }
    if (kind !== 'file') {
      hardProblems.push(`${m.rel} is ${kind === 'symlink' ? 'a symlink' : kind === 'dir' ? 'a directory' : 'not a regular file'}; it is never replaced or written through`);
      continue;
    }
    let haveBuf;
    try { haveBuf = fs.readFileSync(dst); } catch (e) { hardProblems.push(`${m.rel} cannot be read: ${e && e.message}`); continue; }
    const have = sha256Hex(haveBuf);
    if (have === m.sha) { plan.push(Object.assign({ action: 'same', dst }, m)); continue; }
    // The same bytes with CR characters added (a CRLF checkout) is not a file
    // that "differs": nothing of the user's is lost by writing the packaged bytes.
    if (eolOnly(haveBuf, m.srcAbs)) { plan.push(Object.assign({ action: 'eol', dst, prevSha: have }, m)); continue; }
    const tracked = gitro.lines(rootReal, ['ls-files', '--', m.rel]);
    if (!tracked || !tracked.length) { uncommitted.push(m.rel); continue; }
    plan.push(Object.assign({ action: 'replace', dst, prevSha: have }, m));
  }
  if (hardProblems.length) {
    p('  REFUSED — a path is in the way:');
    for (const h of hardProblems) p(`      - ${h}`);
    p('  Nothing was written.');
    return done(1);
  }
  if (uncommitted.length) {
    p('  REFUSED — these files exist, differ from ours, and are not in git, so replacing them could not be undone:');
    for (const u of uncommitted) p(`      - ${u}`);
    p('  Commit them (or move them aside) and run again. Nothing was written.');
    return done(1);
  }

  const creates = plan.filter((x) => x.action === 'create');
  const replaces = plan.filter((x) => x.action === 'replace');
  const eols = plan.filter((x) => x.action === 'eol');
  const sames = plan.filter((x) => x.action === 'same');
  const stale = findStaleTemps(rootReal, group.members.map((m) => m.rel).concat([SYNC_REF]));

  // ── 6. the pointer ─────────────────────────────────────────────────────────
  const ref = syncRefState(rootReal);
  const tipRaw = detectLib.statKind(path.join(payload.root, SYNC_REF)) === 'file'
    ? String(fs.readFileSync(path.join(payload.root, SYNC_REF), 'utf8')).trim() : '';
  const tip = HEX40.test(tipRaw) ? tipRaw : '';
  // OFFERED only for a pointer that is provably unusable. "Cannot tell" and "not
  // here yet" are left untouched however the question is put.
  const refOffer = OFFER_STATES.indexOf(ref.kind) !== -1;
  const refTracked = ref.kind === 'missing' || (gitro.lines(rootReal, ['ls-files', '--', SYNC_REF]) || []).length > 0;

  // ── 7. say what is about to happen ─────────────────────────────────────────
  p('');
  p('  PLAN');
  p(`    new files            : ${creates.length}`);
  p(`    replaced (differ)    : ${replaces.length}`);
  if (eols.length) p(`    line endings only    : ${eols.length}`);
  p(`    already identical    : ${sames.length}`);
  if (replaces.length) {
    p('');
    p('  THESE FILES EXIST HERE AND DIFFER FROM THE PACKAGED COPY:');
    for (const r of replaces) p(`      - ${r.rel}`);
    p('    They are committed, so `git checkout -- <path>` restores yours after the run.');
    p('    The updater cannot run on a mixture of old and new engine files, which is why they are replaced.');
  }
  if (eols.length) {
    p('');
    p('  THESE FILES DIFFER ONLY IN LINE ENDINGS (CR characters, e.g. a CRLF checkout):');
    for (const r of eols) p(`      - ${r.rel}`);
    p('    Their content is the packaged content, so they are rewritten with the packaged bytes without asking.');
    p('    (The engine compares bytes, so a file left with CRLF endings would keep the bundle from verifying.)');
  }
  if (stale.length) {
    p('');
    p('  LEFTOVER temporary file(s) from an earlier run that was interrupted. They are not ours to');
    p('  delete from here, so they stay; delete them yourself and do not commit them:');
    for (const t of stale) p(`      - ${t}`);
  }

  if (opts.dryRun) {
    p('');
    p('  DRY RUN — nothing is written, nothing is asked.');
    for (const c of creates) p(`      would create   ${c.rel}`);
    for (const r of replaces) p(`      would replace  ${r.rel}   (needs --replace-differing, or a yes at the prompt)`);
    for (const r of eols) p(`      would rewrite  ${r.rel}   (line endings only)`);
    pointerExplain(p, ref, tip, refOffer, true);
    p('');
    p('  Nothing was written.');
    return done(0, { dryRun: true });
  }

  // ── 8. confirmations — all gathered BEFORE any write ───────────────────────
  const cancelled = () => {
    p('');
    p('  CANCELLED (Ctrl-C) — nothing was written.');
    return done(130, { cancelled: true });
  };
  if (replaces.length) {
    let ok = false;
    if (opts.replaceDiffering) ok = true;
    else if (ask) {
      ok = await ask(`Replace the ${replaces.length} differing file(s) listed above with the packaged copies?`);
      if (ask.cancelled) return cancelled();
    }
    if (!ok) {
      p('');
      p(`  REFUSED — ${replaces.length} file(s) differ and replacement was not confirmed.`);
      p(ask ? '  You answered no.' : '  To confirm in a non-interactive run, add --replace-differing.');
      p('  Nothing was written.');
      return done(1);
    }
  }

  let writeRef = false;
  if (refOffer) {
    pointerExplain(p, ref, tip, refOffer, false);
    if (!tip) {
      p('    This package does not carry a usable upstream tip, so there is nothing to write there. Left alone.');
    } else if (hidden[SYNC_REF]) {
      p(`    Your .sdd-sync-ref is marked ${hidden[SYNC_REF]} in git's index, so it is not replaced. Left alone.`);
    } else if (!refTracked) {
      p('    Your .sdd-sync-ref is not in git yet, so it is not replaced. Left alone.');
    } else if (opts.setSyncRef) {
      writeRef = true;
      p('    --set-sync-ref was given: yes.');
    } else if (ask) {
      writeRef = await ask('Write the upstream tip into .sdd-sync-ref?');
      if (ask.cancelled) return cancelled();
      if (!writeRef) p('    You answered no. Left alone.');
    } else {
      p('    Not changed. This run is not interactive; to say yes, run again with --set-sync-ref.');
    }
  } else {
    pointerExplain(p, ref, tip, refOffer, false);
    if (opts.setSyncRef && ref.kind !== 'reachable' && ref.kind !== 'odd') {
      p('    --set-sync-ref was given, but it only applies to a pointer that is provably unusable (missing,');
      p('    malformed, outside a fetched upstream\'s history, or the c6092b0 stamp). This one is not, so it is left untouched.');
    } else if (opts.setSyncRef && ref.kind === 'reachable') {
      p('    (--set-sync-ref has nothing to do here.)');
    }
  }

  if (!creates.length && !replaces.length && !eols.length && !writeRef) {
    p('');
    p('  Nothing to write: the updater is already in place and matches this package.');
    const v = verifyBundle(rootReal, group.bundleRel);
    p(v.ok ? `  Verified against ${group.bundleRel}: ${v.checked} files match.` : `  WARNING: ${v.problems.length} file(s) do not match ${group.bundleRel}: ${v.problems.slice(0, 5).join(', ')}`);
    nextSteps(p, false);
    return done(v.ok ? 0 : 1, { wrote: [] });
  }

  // ── 9. write ───────────────────────────────────────────────────────────────
  p('');
  p('  WRITING');
  const runRec = {
    at: new Date().toISOString(),
    generator: `${opts.pkgName || 'logicloom'}@${opts.pkgVersion || 'unknown'}`,
    command: 'update-bootstrap',
    node: process.versions.node,
    payloadSource: payload.source,
    only: [GROUP],
    root: rootReal,
    status: 'in-progress',
    wrote: [], skipped: [], failed: [], notAttempted: []
  };
  const flush = () => {
    if (!receipt) return true;
    try { applyLib.writeReceipt(rootReal, receipt); return true; } catch (e) { return false; }
  };
  if (receipt) { receipt.runs.push(runRec); if (!flush()) { receipt.runs.pop(); p('  REFUSED — the receipt could not be written, so nothing was. Nothing was written.'); return done(1); } }

  const wroteList = []; // { rel, how, unverified? }
  const failures = [];
  const pending = []; // temp files this process created and could not remove
  const ensureParents = (rel) => {
    const parts = rel.split('/');
    let cur = rootReal;
    for (let i = 0; i < parts.length - 1; i++) {
      cur = path.join(cur, parts[i]);
      if (detectLib.statKind(cur) === 'absent') {
        fsops.assertWritableTarget(rootReal, cur);
        fs.mkdirSync(cur);
        runRec.wrote.push({ path: parts.slice(0, i + 1).join('/') + '/', kind: 'dir' });
      }
    }
  };
  const writeOne = (m, replacing) => {
    fsops.assertWritableTarget(rootReal, m.dst);
    ensureParents(m.rel);
    if (replacing) writeViaTemp(m.dst, fs.readFileSync(m.srcAbs), m.mode, { pending });
    else fsops.copyFileNew(m.srcAbs, m.dst, m.mode);
    const got = fsops.sha256File(m.dst);
    const rec = { path: m.rel, kind: 'file', sha256: got };
    if (replacing) { rec.replaced = true; rec.previousSha256 = 'sha256:' + m.prevSha; }
    if (m.action === 'eol') rec.lineEndingsOnly = true;
    const how = replacing ? 'replaced' : 'new';
    if (got !== 'sha256:' + m.sha) {
      // The bytes are ON DISK and they are not the source's. Record that they
      // were written (so the receipt and any uninstall know), mark them failed,
      // and never let the report call them verified.
      rec.hashCheck = 'failed';
      runRec.wrote.push(rec);
      wroteList.push({ rel: m.rel, how, unverified: true });
      p(`      ${replacing ? '~' : '+'} ${m.rel}   !! DID NOT MATCH ITS SOURCE AFTER WRITING`);
      throw new Error(`${m.rel} does not match its source after writing`);
    }
    runRec.wrote.push(rec);
    wroteList.push({ rel: m.rel, how });
    p(`      ${replacing ? '~' : '+'} ${m.rel}${m.action === 'eol' ? '   (line endings only)' : ''}`);
  };

  const ordered = plan.filter((x) => x.action !== 'same');
  for (const s of sames) runRec.skipped.push({ path: s.rel, why: 'identical to the packaged copy; left as it is' });
  let aborted = false;
  for (const m of ordered) {
    if (aborted) { runRec.notAttempted.push({ target: m.rel, why: 'an earlier file failed' }); continue; }
    try { writeOne(m, m.action === 'replace' || m.action === 'eol'); flush(); }
    catch (e) {
      const msg = (e && e.message) || String(e);
      failures.push({ path: m.rel, why: msg });
      runRec.failed.push({ target: m.rel, why: msg });
      p(`      FAILED ${m.rel}: ${msg}`);
      aborted = true; flush();
    }
  }

  let refWritten = false;
  if (writeRef && !aborted) {
    try {
      const dst = path.join(rootReal, SYNC_REF);
      const existed = detectLib.statKind(dst) === 'file';
      const prev = existed ? sha256Hex(fs.readFileSync(dst)) : null;
      fsops.assertWritableTarget(rootReal, dst);
      if (existed) writeViaTemp(dst, Buffer.from(tip + '\n'), fs.statSync(dst).mode & 0o777, { pending });
      else fsops.writeFileNew(dst, tip + '\n');
      const rec = { path: SYNC_REF, kind: 'file', sha256: fsops.sha256File(dst) };
      if (existed) { rec.replaced = true; rec.previousSha256 = 'sha256:' + prev; }
      runRec.wrote.push(rec);
      wroteList.push({ rel: SYNC_REF, how: existed ? 'replaced' : 'new' });
      refWritten = true;
      p(`      ${existed ? '~' : '+'} ${SYNC_REF}   (upstream tip ${tip})`);
      flush();
    } catch (e) {
      const msg = (e && e.message) || String(e);
      failures.push({ path: SYNC_REF, why: msg }); runRec.failed.push({ target: SYNC_REF, why: msg });
      p(`      FAILED ${SYNC_REF}: ${msg}`); flush();
    }
  }

  // ── 10. verify against the installed listing ───────────────────────────────
  const v = verifyBundle(rootReal, group.bundleRel);
  const unverified = wroteList.filter((w) => w.unverified);
  runRec.status = (failures.length || !v.ok) ? 'partial' : 'complete';
  const receiptOk = flush();

  p('');
  p('  RESULT');
  p(`    WROTE      ${wroteList.length} file(s): ${wroteList.filter((w) => w.how === 'new').length} new, ${wroteList.filter((w) => w.how === 'replaced').length} replaced`);
  p(`    UNCHANGED  ${sames.length} (already identical)`);
  p(`    FAILED     ${failures.length}`);
  if (unverified.length) {
    p(`    NOT VERIFIED  ${unverified.length} file(s) were written and did NOT match their source: ${unverified.map((w) => w.rel).join(', ')}`);
  } else if (v.ok) {
    p(`    VERIFIED   all ${v.checked} files match ${group.bundleRel} (the engine's --status will say bundle=complete)`);
  } else {
    p(`    NOT VERIFIED  ${v.problems.length} file(s) do not match ${group.bundleRel}: ${v.problems.slice(0, 5).join(', ')}`);
  }
  p(receipt
    ? (receiptOk ? `    RECEIPT    one run appended to ${receiptLib.RECEIPT_NAME}` : `    RECEIPT    WARNING: could not update ${receiptLib.RECEIPT_NAME}`)
    : '    RECEIPT    none (a template clone has no install receipt; none was created)');
  if (!refWritten && ref.kind !== 'reachable') p(`    ${SYNC_REF}  left as it was`);
  p('');
  p('  EXACT FILES WRITTEN');
  for (const w of wroteList) p(`    ${w.how === 'replaced' ? '~' : '+'} ${w.rel}${w.unverified ? '   (written, but did NOT match its source)' : ''}`);

  // Written paths that .gitignore ignores never show in `git status` and `git add`
  // skips them — the commit this report tells the user to make would silently
  // leave them out. Said plainly, once, by name.
  const ignored = ignoredAmong(rootReal, wroteList.map((w) => w.rel));
  if (ignored.length) {
    p('');
    p(`  NOTE: git ignores ${ignored.length} of the files above (a .gitignore rule matches them), so they will not show in \`git status\``);
    p('  and `git add` will skip them. Un-ignore them (or `git add -f`) if the updater should be committed:');
    for (const i of ignored) p(`    - ${i}`);
  }
  if (pending.length) {
    p('');
    p('  LEFTOVER temporary file(s) this run could not remove. Delete them yourself and do not commit them:');
    for (const t of pending) p(`    - ${path.relative(rootReal, t).split(path.sep).join('/')}`);
  }
  if (failures.length) {
    p('');
    if (unverified.length) {
      p('  FAILED — nothing was rolled back. The file(s) marked above as not matching their source ARE ON DISK and must not be trusted.');
      p('  Restore a replaced one with `git checkout -- <path>` (or delete a new one), then run again to finish.');
    } else {
      p('  FAILED — nothing was rolled back. Files listed above without a warning matched their source after writing;');
      p('  a file whose write failed may be missing or incomplete (delete it if it is). Re-running finishes the rest.');
    }
    for (const f of failures) p(`    - ${f.path}: ${f.why}`);
  }
  nextSteps(p, true, failures.length > 0 || !v.ok);
  const exitCode = (failures.length || !v.ok || (receipt && !receiptOk)) ? 4 : 0;
  return done(exitCode, { wrote: wroteList, verified: v.ok && !unverified.length });
}

function pointerExplain(p, ref, tip, offer, dry) {
  p('');
  p('  UPDATE POINTER (.sdd-sync-ref)');
  if (ref.kind === 'reachable') { p('    Your pointer is fine — it is part of upstream\'s history. Left as it is.'); return; }
  if (ref.kind === 'odd') { p(`    ${POINTER_STATE_TEXT.odd} It is left alone.`); return; }
  p(`    ${POINTER_STATE_TEXT[ref.kind] || 'Your pointer could not be judged.'}${ref.value ? ' (' + ref.value + ')' : ''}`);
  if (!offer) {
    p('    This command leaves it untouched: /update-loom will judge this pointer when it runs.');
    return;
  }
  p('    What writing the upstream tip there means: /update-loom compares your copy with a');
  p('    starting point, and this pointer is how it finds one. Writing the newest upstream');
  p(`    commit this package knows${tip ? ' (' + tip + ')' : ''} there says "start from here":`);
  p('    every 7.0.0 improvement will still be offered, and files you changed become');
  p('    two-way reviews (you see theirs and yours side by side) instead of the finer');
  p('    three-way merge a correct pointer would allow. Nothing else changes.');
  p('    If you leave it alone, /update-loom may ask you to choose a starting point itself,');
  p('    or stop and send you back here.');
  if (dry) p(`    A real run ${tip ? 'would ask' : 'cannot offer this (no tip in this package)'}${tip ? ' (or take --set-sync-ref)' : ''}.`);
}

function nextSteps(p, wrote, failed) {
  p('');
  p('  NEXT');
  if (failed) {
    p('    1. Deal with what FAILED above (it names each file and what to do about it).');
    p('    2. Run this command again: it skips what is already in place and finishes the rest.');
    p('    3. Only then commit and run /update-loom. Look at `git status` first; this command commits nothing.');
  } else if (wrote) {
    p('    1. Look at `git status`: the files above are the only change. This command commits nothing.');
    p('    2. Commit them yourself.');
    p('    3. Run /update-loom in Claude Code.');
  } else {
    p('    Run /update-loom in Claude Code. (Commit anything uncommitted first.)');
  }
  p('    This command ran nothing else.');
}

// Re-verify every member of the INSTALLED listing, exactly as the engine's
// --status does: a path that is missing or whose bytes differ is a problem.
function verifyBundle(root, bundleRel) {
  const abs = path.join(root, bundleRel);
  let text;
  try { text = fs.readFileSync(abs, 'utf8'); } catch (e) { return { ok: false, checked: 0, problems: [bundleRel + ' (missing)'] }; }
  const listing = parseListing(text);
  const problems = [];
  for (const r of listing.rows) {
    try {
      if (sha256Hex(fs.readFileSync(path.join(root, r.rel))) !== r.hash) problems.push(r.rel);
    } catch (e) { problems.push(r.rel + ' (missing)'); }
  }
  return { ok: listing.rows.length > 0 && !problems.length && !listing.bad.length, checked: listing.rows.length, problems };
}

module.exports = { run, resolveGroup, parseListing, syncRefState, verifyBundle, writeViaTemp, GROUP, SYNC_REF };
