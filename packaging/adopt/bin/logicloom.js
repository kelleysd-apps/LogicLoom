#!/usr/bin/env node
'use strict';
// logicloom — the LogicLoom CLI entry point.
//
// SUBCOMMAND DISPATCH, AND THE ONE RULE THAT MATTERS HERE
// -----------------------------------------------------------------------------
// argv[0] after the binary is the subcommand. An absent or unrecognised
// subcommand prints usage and exits NON-ZERO. It does NOT fall through to
// `init`.
//
// That is not tidiness. `npx logicloom` is a thing someone types in a repo they
// care about, often just to see what the tool is, and a bare invocation that
// starts installing is the same class of surprise as an installer with no
// confirm. The tool does nothing until it is told which thing to do.
//
// NAMING — standard unless no standard exists
// -----------------------------------------------------------------------------
// `init` is the near-universal verb for "set this up in my existing project":
// `prisma init`, `tailwindcss init`, `eslint --init`, `tsc --init`. That is the
// convention this tool is in, so that is the word.
//
// It is deliberately NOT `create-*`. npm formalises that other convention —
// `npm init foo` execs `create-foo`, and `npm create` is an alias for `npm init`
// — and it means SCAFFOLD A NEW PROJECT. This tool does the opposite: it merges
// into a project that already exists. The package is correspondingly not named
// `create-logicloom`.
//
// `adopt` is kept as a HIDDEN ALIAS. It is the more precise word for what
// actually happens (merge into an existing project, with a review step, rather
// than write fresh config) and it is the word the design docs use — so typing it
// works. It is not advertised: one documented way to do a thing.
//
// `init` is currently the ONLY subcommand that INSTALLS LogicLoom. The shape
// leaves room for a later `doctor` without forcing a second package; the usage
// text says so plainly rather than implying a suite that does not exist.
//
// `update-bootstrap` is the second subcommand and installs something much
// smaller: the updater bundle, nothing else, so /update-loom can run in a copy
// whose old update command cannot deliver it (design §3.3). It is a separate
// operation from `init` — it works in an already-installed copy, which `init`
// refuses — and lives in lib/update-bootstrap.js.
//
// WHAT `init` DOES: it PLANS, always. Without `--apply` it writes nothing, in
// any flag combination. With `--apply` it re-plans at write time and installs
// only the targets named by a MANDATORY `--only=`.
//
// The write path is /scaffold-environments' shape, deliberately: plan first and
// always, `--only=` mandatory with the write flag, no `--force`, a second run is
// a no-op that says so. See lib/apply.js for the eight refusals it enforces.

const fs = require('node:fs');
const path = require('node:path');

const PKG_ROOT = path.resolve(__dirname, '..');

// The procedure written for a coding agent. Named once; `lib/plan.js` names the
// same file in the plan's `agentGuide` field, so both routes point at one file.
const AGENT_GUIDE = 'AGENT-INSTALL.md';

let PKG = { name: 'logicloom', version: 'unknown' };
try { PKG = JSON.parse(fs.readFileSync(path.join(PKG_ROOT, 'package.json'), 'utf8')); } catch (e) { /* dev */ }

// Advertised subcommands. `adopt` is handled below but deliberately absent here.
const SUBCOMMANDS = {
  init: {
    summary: 'Set LogicLoom up in this repository (new or existing).',
    detail: 'Plans by default and writes nothing. `--apply --only=<targets>` installs what you name.'
  },
  'update-bootstrap': {
    summary: 'Install just the updater, so /update-loom can run in this copy.',
    detail: 'For a copy whose old update command cannot deliver it. Run `update-bootstrap --help`.'
  }
};

// Accepted but not advertised. See the naming note above.
const HIDDEN_ALIASES = { adopt: 'init' };

function usage() {
  const L = [];
  L.push(`${PKG.name} ${PKG.version} — LogicLoom`);
  L.push('');
  L.push('USAGE');
  L.push(`  npx ${PKG.name} <subcommand> [dir] [options]`);
  L.push('');
  L.push('SUBCOMMANDS');
  for (const name of Object.keys(SUBCOMMANDS)) {
    L.push(`  ${name.padEnd(17)} ${SUBCOMMANDS[name].summary}`);
    L.push(`  ${' '.repeat(17)} ${SUBCOMMANDS[name].detail}`);
  }
  L.push('');
  L.push('  `init` is currently the ONLY subcommand that installs LogicLoom; `update-bootstrap`');
  L.push('  installs only the updater. There is no suite behind this shape yet — it exists so');
  L.push('  a later `doctor` needs no second package.');
  L.push('');
  L.push('  Options for `update-bootstrap` are in `update-bootstrap --help`.');
  L.push('');
  L.push('OPTIONS for `init`');
  L.push('  [dir]                Repository to work on (default: current directory)');
  L.push('  --dry-run            Report what would be done and write nothing. THIS IS THE');
  L.push('                       DEFAULT — a plan happens on every invocation.');
  L.push('  --apply              Write. Requires --only. Re-plans at write time and applies');
  L.push('                       from that, never from a plan file.');
  L.push('  --only=<a,b>         MANDATORY with --apply. What to install. There is no');
  L.push('                       "apply everything by omission".');
  L.push('  --plan <file>        A plan JSON you reviewed. Not an instruction set: the fresh');
  L.push('                       plan is compared against it and any divergence REFUSES.');
  L.push('  --payload <dir>      Harness tree to install');
  L.push('                       (default: the packaged payload/, else a dev checkout)');
  L.push('  --manifest <file>    Payload manifest (default: <pkg>/payload-manifest.txt)');
  L.push('  --claude-md=<mode>   How the harness instructions reach the model. One of:');
  const cm = require('../lib/claude-md');
  for (const m of cm.MODES) L.push(`                         ${m.padEnd(7)} ${cm.MODE_SUMMARY[m]}`);
  L.push(`                       Also settable as ${cm.ENV_VAR}=<mode>, so a scripted or CI`);
  L.push('                       install needs no prompt. There is no prompt in any case:');
  L.push('                       the plan presents the options, the flag decides, the apply');
  L.push('                       executes exactly that. Same input, same output, every time.');
  L.push('                       With no CLAUDE.md in the repo the question is not asked and');
  L.push('                       `import` collapses to `rules` — this tool never creates one.');
  L.push('  --json               Emit the plan as JSON on stdout instead of a report');
  L.push('  --agent-guide        Print AGENT-INSTALL.md — the install procedure written for');
  L.push('                       a CODING AGENT driving this on a user\'s behalf: which plan');
  L.push('                       fields to read, which questions to put to the user, how to');
  L.push('                       build the apply command, and what the refusals are. Writes');
  L.push('                       nothing and reads no repository.');
  L.push('  -h, --help           This text');
  L.push('');
  L.push('--only TARGETS');
  const applyLib = require('../lib/apply');
  for (const t of applyLib.ALL_TARGETS) {
    L.push(`  ${t.padEnd(20)} ${applyLib.TARGETS[t].summary}`);
  }
  L.push(`  ${'all'.padEnd(20)} = ${applyLib.IN_ALL.join(' + ')}.  \`hooks\` is NOT in \`all\` and must be`);
  L.push('                       named: it changes what YOUR sessions may do in this repo,');
  L.push('                       and nothing installs a governance floor as a side effect.');
  L.push('');
  L.push('  There is NO --force. If a file already exists, it stays. Move it aside');
  L.push('  yourself if you want ours. Nothing is ever deleted, truncated or moved.');
  L.push('');
  L.push('EXIT CODES');
  L.push('  0  plan produced and an apply would be clear / the apply succeeded or was a no-op');
  L.push('  1  an apply is BLOCKED, refused, or the reviewed plan is stale');
  L.push('  2  usage error, or no subcommand given');
  L.push('  3  the plan could not be produced (unreadable manifest, git unavailable)');
  L.push('  4  PARTIAL apply — some targets landed and some did not; the report says which');
  L.push('');
  L.push('This command never runs mutating git, and without --apply it writes nothing.');
  return L.join('\n');
}

function parseInitArgs(argv) {
  const opts = { target: null, payload: null, manifest: null, json: false, help: false,
                 dryRun: true, apply: false, only: null, planFile: null, claudeMd: null,
                 agentGuide: false };
  const needsValue = (name, v) => (v === undefined ? { error: `option '${name}' requires a value` } : null);

  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    let err = null;
    if (a === '--json') opts.json = true;
    else if (a === '--agent-guide' || a === '--agent-instructions') opts.agentGuide = true;
    else if (a === '--dry-run') opts.dryRun = true;
    else if (a === '--apply') { opts.apply = true; opts.dryRun = false; }
    else if (a === '--only') { opts.only = argv[++i]; err = needsValue(a, opts.only); }
    else if (a.indexOf('--only=') === 0) opts.only = a.slice(7);
    else if (a === '--claude-md') { opts.claudeMd = argv[++i]; err = needsValue(a, opts.claudeMd); }
    else if (a.indexOf('--claude-md=') === 0) opts.claudeMd = a.slice(12);
    else if (a === '--plan') { opts.planFile = argv[++i]; err = needsValue(a, opts.planFile); }
    else if (a.indexOf('--plan=') === 0) opts.planFile = a.slice(7);
    // There is deliberately no --force. Naming it here so the refusal is a
    // message rather than "unknown option".
    else if (a === '--force' || a === '-f' || a.indexOf('--force=') === 0) {
      return { error: 'there is no --force, and there will not be. If a file already exists it stays; ' +
                      'move it aside yourself. No blocking precondition is overridable.' };
    }
    else if (a === '-h' || a === '--help') opts.help = true;
    else if (a === '--target' || a === '--root') { opts.target = argv[++i]; err = needsValue(a, opts.target); }
    else if (a.indexOf('--target=') === 0) opts.target = a.slice(9);
    else if (a.indexOf('--root=') === 0) opts.target = a.slice(7);
    else if (a === '--payload') { opts.payload = argv[++i]; err = needsValue(a, opts.payload); }
    else if (a.indexOf('--payload=') === 0) opts.payload = a.slice(10);
    else if (a === '--manifest') { opts.manifest = argv[++i]; err = needsValue(a, opts.manifest); }
    else if (a.indexOf('--manifest=') === 0) opts.manifest = a.slice(11);
    else if (a.charAt(0) === '-') return { error: `unknown option '${a}'` };
    // Positional directory — the shape `prisma init`/`tsc --init` users expect.
    else if (opts.target === null) opts.target = a;
    else return { error: `unexpected second positional argument '${a}'` };
    if (err) return err;
  }
  if (opts.target === null) opts.target = process.cwd();
  return opts;
}

function cmdInit(argv) {
  const opts = parseInitArgs(argv);
  if (opts.error) { process.stderr.write(opts.error + '\n\n' + usage() + '\n'); return 2; }
  if (opts.help) { process.stdout.write(usage() + '\n'); return 0; }

  // ── the agent guide ───────────────────────────────────────────────────────
  // An OUTPUT MODE rather than only a file, because of the chicken-and-egg: the
  // agent's project does not have LogicLoom yet, so this cannot be a skill or a
  // slash command, and an agent has no reason to go reading inside node_modules.
  // `npx logicloom init --agent-guide` needs nothing installed and nothing
  // resolved — no target, no payload, no git — so it answers before the first
  // plan, which is when an agent needs it.
  if (opts.agentGuide) {
    const guide = path.join(PKG_ROOT, AGENT_GUIDE);
    let text;
    try { text = fs.readFileSync(guide, 'utf8'); }
    catch (e) {
      process.stderr.write(`ERROR: ${AGENT_GUIDE} is missing from this package (${guide}).\n`);
      return 3;
    }
    process.stdout.write(text.endsWith('\n') ? text : text + '\n');
    return 0;
  }

  let targetAbs;
  try {
    targetAbs = path.resolve(opts.target);
    if (!fs.statSync(targetAbs).isDirectory()) throw new Error('not a directory');
  } catch (e) {
    process.stderr.write(`ERROR: target is not a readable directory: ${opts.target}\n`);
    return 2;
  }

  // Validated HERE so a typo is a usage error (exit 2) rather than a plan
  // error, and so it is caught before any tree is read.
  const claudeMdLib = require('../lib/claude-md');
  const cmReq = claudeMdLib.requestedMode(opts.claudeMd, process.env);
  if (cmReq.error) { process.stderr.write('ERROR: ' + cmReq.error + '\n'); return 2; }

  const planLib = require('../lib/plan');
  const renderLib = require('../lib/render');
  const applyLib = require('../lib/apply');

  // ── THE WRITE PATH ────────────────────────────────────────────────────────
  // Reached only by an explicit `--apply`, and only with an explicit `--only=`.
  // `--only` without `--apply` is a usage error rather than a silent no-op: it
  // is what someone types when they believe they are installing.
  if (opts.only !== null && !opts.apply) {
    process.stderr.write('ERROR: --only has no meaning without --apply. Nothing was done.\n' +
                         'Run without both to see the plan, then add --apply --only=<targets>.\n');
    return 2;
  }
  if (opts.apply) {
    const only = applyLib.parseOnly(opts.only);
    if (only.error) { process.stderr.write('ERROR: ' + only.error + '\n'); return 2; }
    let res;
    try {
      res = applyLib.apply({
        pkgRoot: PKG_ROOT,
        pkgName: PKG.name,
        pkgVersion: PKG.version,
        target: targetAbs,
        payload: opts.payload,
        manifest: opts.manifest,
        planFile: opts.planFile,
        claudeMd: opts.claudeMd,
        only: only.targets
      });
    } catch (e) {
      process.stderr.write('ERROR: the apply aborted before writing anything: ' + (e && e.message) + '\n');
      return 3;
    }
    process.stdout.write(res.report + '\n');
    return res.exitCode;
  }

  let plan;
  try {
    plan = planLib.build({
      pkgRoot: PKG_ROOT,
      pkgName: PKG.name,
      pkgVersion: PKG.version,
      target: targetAbs,
      payload: opts.payload,
      manifest: opts.manifest,
      claudeMd: opts.claudeMd
    });
  } catch (e) {
    process.stderr.write('ERROR: could not produce a plan: ' + (e && e.message) + '\n');
    return 3;
  }

  // The ONLY consumer of stdout's TTY-ness, and it changes the report's header
  // and nothing else. `--json` is unaffected in either direction: a machine that
  // already asked for data gets exactly the bytes it asked for.
  //
  // `!isTTY` is read as "a program captured this", never as "no human is here":
  // agent harnesses that allocate a pty look identical to a terminal, so the
  // agent pointer leads the report in BOTH cases and this flag only decides how
  // full it is. See lib/render.js agentHeader() for the argument in full.
  if (opts.json) process.stdout.write(JSON.stringify(plan, null, 2) + '\n');
  else process.stdout.write(renderLib.render(plan, { isTTY: process.stdout.isTTY === true }) + '\n');

  return plan.applyReady ? 0 : 1;
}

// ── update-bootstrap ──────────────────────────────────────────────────────────
function updateBootstrapUsage() {
  const L = [];
  L.push(`${PKG.name} update-bootstrap — install the updater so /update-loom can run`);
  L.push('');
  L.push('USAGE');
  L.push(`  npx ${PKG.name} update-bootstrap [dir] [options]`);
  L.push('');
  L.push('WHEN TO USE IT');
  L.push('  Your copy\'s old /update-framework cannot hand you the new updater: .sdd-sync-ref is');
  L.push('  missing, or names a commit upstream does not have (the c6092b0 stamp of the v6.3.0,');
  L.push('  v6.4.1 and v6.5.0 tag clones). This installs the updater files and nothing else;');
  L.push('  then /update-loom does the rest. It works in a template clone and in a copy');
  L.push('  installed with `init`. KNOWN_ISSUES.md has the same repair by hand.');
  L.push('');
  L.push('WHAT IT WRITES');
  L.push('  Only the files of the updater bundle (the paths in');
  L.push('  plugins/loom-maintenance/updates/BUNDLE.sha256, plus that listing), checked against');
  L.push('  their hashes before and after. It lists every file it wrote. In a copy installed');
  L.push('  with `init` it appends one run to .logicloom-adopt-receipt.json; a template clone');
  L.push('  gets no receipt. It commits nothing, deletes nothing, and runs nothing else — you');
  L.push('  commit the result, then run /update-loom.');
  L.push('');
  L.push('WHAT IT REFUSES');
  L.push('  - a repository with uncommitted changes (commit or stash them first)');
  L.push('  - a file at one of those paths that already exists and differs, unless you confirm');
  L.push('    replacing it (a prompt, or --replace-differing). It names the files first.');
  L.push('  - a symlink in the way, a damaged receipt, or a package whose files do not match');
  L.push('    their listed hashes');
  L.push('  - a path marked skip-worktree or assume-unchanged in git\'s index (git cannot see edits to it)');
  L.push('');
  L.push('THE UPDATE POINTER (.sdd-sync-ref)');
  L.push('  If it is missing, malformed, names a commit outside an already-fetched upstream\'s');
  L.push('  history, or is the known-bad c6092b0 stamp, this explains what writing the newest');
  L.push('  upstream commit it knows there would mean (every 7.0.0 improvement is still offered;');
  L.push('  files you changed become two-way reviews) and writes it ONLY after an explicit yes.');
  L.push('  A pointer it merely cannot check (a commit this copy has not fetched yet, or no');
  L.push('  upstream fetched) is left untouched: /update-loom will judge it when it runs.');
  L.push('');
  L.push('OPTIONS');
  L.push('  [dir]                Repository top level (default: current directory)');
  L.push('  --dry-run            Say what would be written and asked; write nothing');
  L.push('  --replace-differing  Confirm replacing existing files that differ (non-interactive)');
  L.push('  --set-sync-ref       Say yes to writing .sdd-sync-ref when it is provably unusable');
  L.push('                       (non-interactive). Ignored when the pointer is fine or cannot be judged.');
  L.push('  --payload <dir>      Tree to install from (default: the packaged payload/)');
  L.push('  --manifest <file>    Payload manifest (default: <pkg>/payload-manifest.txt)');
  L.push('  -h, --help           This text');
  L.push('');
  L.push('EXIT CODES');
  L.push('  0  installed, or already in place; the pointer may have been left alone');
  L.push('  1  refused (nothing written)');
  L.push('  2  usage error');
  L.push('  3  the package itself is wrong (manifest, payload, git unavailable)');
  L.push('  4  PARTIAL — some files landed and some did not (or landed but did not match their');
  L.push('     source); the report says which');
  L.push('  130  cancelled with Ctrl-C at a question; nothing was written');
  return L.join('\n');
}

function parseUpdateBootstrapArgs(argv) {
  const opts = { target: null, payload: null, manifest: null, help: false,
                 dryRun: false, replaceDiffering: false, setSyncRef: false };
  const needsValue = (name, v) => (v === undefined ? { error: `option '${name}' requires a value` } : null);
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    let err = null;
    if (a === '-h' || a === '--help') opts.help = true;
    else if (a === '--dry-run') opts.dryRun = true;
    else if (a === '--replace-differing') opts.replaceDiffering = true;
    else if (a === '--set-sync-ref') opts.setSyncRef = true;
    else if (a === '--force' || a === '-f' || a.indexOf('--force=') === 0) {
      return { error: 'there is no --force. A file that differs is replaced only after you confirm it: ' +
                      '--replace-differing, or answer the prompt.' };
    }
    else if (a === '--target' || a === '--root') { opts.target = argv[++i]; err = needsValue(a, opts.target); }
    else if (a.indexOf('--target=') === 0) opts.target = a.slice(9);
    else if (a.indexOf('--root=') === 0) opts.target = a.slice(7);
    else if (a === '--payload') { opts.payload = argv[++i]; err = needsValue(a, opts.payload); }
    else if (a.indexOf('--payload=') === 0) opts.payload = a.slice(10);
    else if (a === '--manifest') { opts.manifest = argv[++i]; err = needsValue(a, opts.manifest); }
    else if (a.indexOf('--manifest=') === 0) opts.manifest = a.slice(11);
    else if (a.charAt(0) === '-') return { error: `unknown option '${a}'` };
    else if (opts.target === null) opts.target = a;
    else return { error: `unexpected second positional argument '${a}'` };
    if (err) return err;
  }
  if (opts.target === null) opts.target = process.cwd();
  return opts;
}

// The yes/no prompt lives in lib/prompt.js, deliberately not in this file: `init` never
// reads stdin (tests/contract/test_adopt_rules.sh pins that for this file and the
// applier), and only update-bootstrap may ask a question.

async function cmdUpdateBootstrap(argv) {
  const opts = parseUpdateBootstrapArgs(argv);
  if (opts.error) { process.stderr.write(opts.error + '\n\n' + updateBootstrapUsage() + '\n'); return 2; }
  if (opts.help) { process.stdout.write(updateBootstrapUsage() + '\n'); return 0; }
  let targetAbs;
  try {
    targetAbs = path.resolve(opts.target);
    if (!fs.statSync(targetAbs).isDirectory()) throw new Error('not a directory');
  } catch (e) {
    process.stderr.write(`ERROR: target is not a readable directory: ${opts.target}\n`);
    return 2;
  }
  const bootstrap = require('../lib/update-bootstrap');
  let res;
  try {
    res = await bootstrap.run({
      pkgRoot: PKG_ROOT, pkgName: PKG.name, pkgVersion: PKG.version,
      target: targetAbs, payload: opts.payload, manifest: opts.manifest,
      dryRun: opts.dryRun, replaceDiffering: opts.replaceDiffering, setSyncRef: opts.setSyncRef,
      ask: require('../lib/prompt').ttyAsk()
    });
  } catch (e) {
    process.stderr.write('ERROR: update-bootstrap aborted: ' + (e && e.message) + '\n');
    return 3;
  }
  return res.exitCode;
}

function resolveSubcommand(sub) {
  if (Object.prototype.hasOwnProperty.call(SUBCOMMANDS, sub)) return sub;
  if (Object.prototype.hasOwnProperty.call(HIDDEN_ALIASES, sub)) return HIDDEN_ALIASES[sub];
  return null;
}

function main(argv) {
  const sub = argv[0];

  if (sub === undefined || sub === '-h' || sub === '--help' || sub === 'help') {
    // --help is a request; no subcommand is a usage error. Both print the same
    // text, and they exit differently on purpose.
    const asked = sub !== undefined;
    process.stdout.write(usage() + '\n');
    if (!asked) {
      process.stderr.write('\nERROR: no subcommand given. Nothing was done.\n');
      return 2;
    }
    return 0;
  }

  if (sub === '--version' || sub === '-v') {
    process.stdout.write(PKG.version + '\n');
    return 0;
  }

  const resolved = resolveSubcommand(sub);
  if (resolved === null) {
    process.stderr.write(`ERROR: unknown subcommand '${sub}'. Nothing was done.\n\n`);
    process.stderr.write(usage() + '\n');
    return 2;
  }

  if (resolved === 'init') return cmdInit(argv.slice(1));
  if (resolved === 'update-bootstrap') return cmdUpdateBootstrap(argv.slice(1));
  /* istanbul ignore next — unreachable: every advertised subcommand is dispatched above */
  return 2;
}

if (require.main === module) {
  // `main` returns a number, or a Promise of one for the subcommand that prompts.
  Promise.resolve(main(process.argv.slice(2))).then((code) => { process.exitCode = code; });
}

module.exports = { main, usage, SUBCOMMANDS, HIDDEN_ALIASES, resolveSubcommand, AGENT_GUIDE };
