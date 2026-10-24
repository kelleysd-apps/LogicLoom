# logicloom

**A governed multi-agent harness for Claude Code, installed into a repository you already have.**

`logicloom init` plans its own installation, shows you the plan, and applies only
the parts you name. It is built to be safe to point at a repository you care
about: without `--apply` it has no write path at all.

```bash
cd /path/to/your/project
npx logicloom init .
```

That plans and writes nothing. Read what it proposes, then install what you want.

## The two phases

**Plan** — the default, on every invocation. Reports the mode it chose and why,
what it would write, what it would merge, anything blocking, and the decisions it
needs from you. No write path exists in this phase.

**Apply** — requires `--apply` *and* `--only`. There is no "install everything by
omission."

```bash
npx logicloom init . --apply --only=all --claude-md=rules
npx logicloom init . --apply --only=hooks        # the governance floor, opt-in
```

## What `--only` installs

| Target | What lands |
|---|---|
| `harness` | the harness tree — `.logic-loom/`, `plugins/`, `.claude/{hooks,commands,context,agents}`, `.docs/` |
| `gitignore` | the harness ignore block, appended to your `.gitignore` inside a marked fence |
| `rules` | the operating instructions — `.claude/rules/logicloom-*.md` |
| `hooks` | registers the governance hooks in `.claude/settings.json` |
| `all` | `harness` + `gitignore` + `rules` |

**`hooks` is deliberately not in `all`.** It changes what your Claude Code
sessions are allowed to do in this repository, and nothing installs a governance
floor as a side effect. Name it if you want it.

## What it will not do

These are enforced in code, not merely intended (for `init`; `update-bootstrap`,
below, replaces an updater file that differs only after you confirm it):

- **Never deletes, truncates, or moves your files.**
- **Never overwrites a file it did not create.** `copyFileNew` opens with `'wx'`,
  so the kernel refuses an existing path.
- **Never runs a mutating git command.**
- **There is no `--force`.** If a file is already there, it stays. Move it aside
  yourself if you want ours.

The only files of yours it ever edits are merge targets you approve —
`.gitignore`, and `.claude/settings.json` if you asked for `hooks` — and both are
appended to behind marked fences, never rewritten.

## Uninstalling

Every path written is recorded in `.logicloom-adopt-receipt.json`, whose
`uninstall` object is the reversal procedure for *your* install specifically.

It is a list you run rather than a command this package ships, because a tool
that refuses to delete should not carry a delete path. The procedure distinguishes
files it created from files it merely merged into, removes directories
non-recursively so anything you added inside one survives, and records a `sha256`
per file so it can tell a file you never touched from one you have since made
your own — a mismatch means the file is yours now, and it says to keep it.

## When updates cannot reach you: `update-bootstrap`

`init` installs LogicLoom once. Updates after that come from `/update-loom`
inside Claude Code. A copy whose old `/update-framework` cannot deliver the new
updater — `.sdd-sync-ref` is missing, or holds the `c6092b0` stamp that the
v6.3.0, v6.4.1 and v6.5.0 tag clones carry — is stuck before it starts.
`update-bootstrap` gets the updater onto it:

```bash
cd /path/to/your/project          # the repository top level
npx logicloom@7 update-bootstrap --dry-run     # what it would do; writes nothing
npx logicloom@7 update-bootstrap               # do it
git status                                      # the listed files are the only change
git add -A && git commit -m "Install the LogicLoom updater"
# then run /update-loom in Claude Code
```

It works in a template clone and in a copy installed with `init`.

- **Writes only the updater.** The files `plugins/loom-maintenance/updates/BUNDLE.sha256`
  lists, plus that listing — nothing else. It checks them against their hashes
  before and after, and prints every file it wrote.
- **Receipt.** A copy installed with `init` gets one run appended to
  `.logicloom-adopt-receipt.json`. A template clone has no receipt and gets none.
- **Commits nothing and runs nothing else.** You commit the result, then run
  `/update-loom`.
- **Refuses a dirty tree** (commit or stash first), a symlink in the way, a
  damaged receipt, and a package whose files do not match their listed hashes.
  Nothing is written on a refusal.
- **A file that already exists and differs** is replaced only after you confirm
  — the prompt, or `--replace-differing` when there is no terminal. It names the
  files first; they are committed, so `git checkout -- <path>` brings yours back.
  There is still no `--force`.
- **The update pointer.** `.sdd-sync-ref` is offered a new value only when it is
  *provably* unusable: missing, not a commit id, a commit that is not part of an
  upstream this copy has already fetched, or the `c6092b0` stamp. For those it
  explains what writing the newest upstream commit it knows there means — every
  7.0.0 improvement is still offered; files you changed become two-way reviews
  instead of three-way merges — and writes it only after a yes (the prompt, or
  `--set-sync-ref` with no terminal). "Cannot tell" is **not** "unusable": a
  pointer naming a commit this copy has not fetched yet, or checked before any
  fetch, is left untouched — `/update-loom` will judge it when it runs, and
  `--set-sync-ref` does not override that. This command never fetches.
- **Line endings, ignored files, hidden edits.** A file identical to the packaged
  copy except for CR characters (a CRLF checkout) is not "differing"; it is
  rewritten with the packaged bytes. A written path that `.gitignore` ignores is
  named in the report (git will not show or add it). A group path flagged
  `skip-worktree` or `assume-unchanged` refuses the run — git cannot see edits
  to it.
- **Ctrl-C** at a question is a no, stops the run before anything is written, and
  exits `130`.
- **Uninstall.** A file that was replaced (it was yours, committed) is never
  listed for deletion in the receipt's uninstall procedure; it is listed under
  `remove.restoreFromGit`, to be restored from git.

Exit codes: `0` installed or already in place; `1` refused (nothing written);
`2` usage; `3` the package itself is wrong; `4` partial (the report says which
files, and any that landed but did not match their source); `130` cancelled with
Ctrl-C (nothing written).
`KNOWN_ISSUES.md` has the same repair by hand.

## Requirements

- **Node.js ≥ 20**
- **git**
- **bash** — for the `.gitignore` merge. Any version ≥ 3.2, including the one
  macOS ships.
- **python3** — only for the `.claude/settings.json` merge, so only if you install
  `hooks`.
- **`jq` or `python3` on PATH at session time** if you install `hooks`. The
  governance hooks parse Claude Code's payload and fall back between them; without
  either, some guards cannot read what they are guarding.

The plan reports what it actually found on your machine, so you see any of these
missing before you install rather than partway through.

## Driving this from a coding agent

```bash
npx logicloom init --agent-guide     # the procedure, written for an agent
npx logicloom init . --json          # the plan as data
```

`--agent-guide` prints the install procedure written for an agent acting on a
user's behalf: which plan fields to read, which questions to put to the user, how
to assemble the apply command, and what the refusals mean. It writes nothing and
reads no repository.

## Notes

- Run it from the **repository root**. Installing into a subdirectory of a repo is
  refused — Claude Code loads `.claude/` from the session root, so a nested
  install would be non-functional.
- Re-running an apply is a no-op. The tool recognises its own footprint and
  refuses to double-write; if you edit one of the merge targets afterwards, it
  refuses rather than silently reconciling.
- POSIX only today. On native Windows the merges need bash and python3, and the
  installed hooks are shell scripts.

## Links

- **Repository**: https://github.com/kelleysd-apps/LogicLoom
- **Issues**: https://github.com/kelleysd-apps/LogicLoom/issues

MIT licensed.
