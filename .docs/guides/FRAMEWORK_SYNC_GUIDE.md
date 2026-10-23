# Framework Synchronization Guide

How a project built from LogicLoom pulls in upstream framework enhancements —
safely, with one method and no chance of committing to the wrong repo.

## How updates work — read this first

**`/update-loom` is the updater.** Run it from inside Claude Code:

```
/update-loom
/update-loom undo
```

It shows a short list of **named improvements**, each with one plain sentence on
what it does for you. Each improvement is a note
(`plugins/loom-maintenance/updates/<release>/<id>.md`) with an executable check,
so it is offered only where it applies and counted done only when the check
passes. Files you never changed take the new version. Files you changed are
adapted around your edits by a read-only agent, and you see the result before
anything lands. The whole update is **one commit on your current branch**;
`/update-loom undo` reverses it. It never pushes. The procedure of record is the
`update-loom` skill (`plugins/loom-maintenance/skills/update-loom/SKILL.md`).

**On a 6.x copy, `/update-framework` is what you have.** It is **fetch-only**,
**proposal-based**, **additive-only**, and **never merges**. The `/update-framework`
a 6.x copy already has is the old one: it has no handover step and does not know
about `/update-loom`. Run it once and accept what it offers, at least every path
listed in `plugins/loom-maintenance/updates/BUNDLE.sha256`; declining the rest
loses nothing, because it all comes through `/update-loom`. Then run
`/update-loom`. Once a copy carries the 7.0.0 `/update-framework`, its first step
asks whether the new updater has arrived and, if it has, hands over to
`/update-loom`. Its procedure of record is the `framework-updater` skill
(`plugins/loom-maintenance/skills/framework-updater/SKILL.md`).

### Safety invariants (why it can't misfire)

1. **No `upstream` remote — ever.** The upstream is fetched **ad-hoc** into the
   namespaced ref `refs/loom-upstream/main`. LogicLoom never runs
   `git remote add upstream`, so there is nothing to `git push upstream` to. The
   ref is pruned after each run and re-fetched next time.
2. **Your commits only go to `origin`.** Accepted changes are applied to **your
   current branch** and committed there (gated by Principle VI — the
   `git-safety-gate` hook prompts for every commit). Updates never push, pull, or
   merge against upstream.
3. **Upstream history only.** It diffs `sync-ref..refs/loom-upstream/main` —
   upstream's *own* history. It never diffs your work against upstream and never
   produces merge conflicts.
4. **One source of truth for the URL.** See below — never derived from `origin`.

## Retired plugins and other one-off changes

Plugins LogicLoom has retired (renamed, folded into a domain brief, replaced by a
native Claude Code feature, or removed) are listed by name in
`.logic-loom/config/retired-plugins.txt`. `/update-loom` offers the removal as an
ordinary improvement note, with a check that looks for the plugin in your copy,
and you can remove it, keep it as your own, or skip it. A change that no file
diff can express (a text edit inside a file you own, a path that moved) ships the
same way: as a note with a check.

## Where the upstream URL comes from

Resolution precedence (in `extract-proposals.sh`, the 6.x updater; `/update-loom`
reads the committed config file and takes a different upstream only with an
explicit fork flag after you confirm the URL):

1. `LOOM_UPSTREAM_URL` environment variable (per-run override), then
2. `.logic-loom/config/framework-upstream.conf` (`LOOM_UPSTREAM_URL`, else
   `LOOM_UPSTREAM_REPO` → `https://github.com/<repo>.git`).

The config ships with the template and is **stamped at release** with the real
public template repo, so a fresh project already points at the right upstream. It
is **never** derived from `origin` (origin is *your* repo — the wrong direction).
A custom fork can override per run: `export LOOM_UPSTREAM_URL=https://…/your-fork.git`.

## Fresh template instance (Use this template / fork)

A project created from the public template already ships a correct
`.sdd-sync-ref` and `framework-upstream.conf` — just run `/update-loom` (or
`/update-framework` on a 6.x copy). The first run on a freshly-cut template
usually shows little or nothing (you're current); later releases show their
deltas. If `.sdd-sync-ref` is missing (e.g. a fork deleted it), the old
`/update-framework` sets the baseline to the current upstream HEAD,
adopts nothing, and tells you to re-run later.

## Troubleshooting

- **Update stops at the start: `.sdd-sync-ref` missing, or "NOT reachable from upstream main".**
  Step-by-step repairs for the missing file, the `c6092b0` tag clones and the
  v6.3.1 / v6.4.0 clones are in `KNOWN_ISSUES.md`; `npx logicloom@7 update-bootstrap`
  (ships with 7.0.0) is the shortcut. Background:
  An upstream release PR was squash- or rebase-merged, breaking the single-parent
  chain the sync baseline depends on. This shipped in **v6.3.1** and **v6.4.0**;
  see `KNOWN_ISSUES.md`.
  - **On v6.4.1+ this repairs itself** — `/update-framework` recognises the two
    known-bad baselines, rewrites `.sdd-sync-ref` to the matching `main` commit,
    prints a notice, and continues with the changes you were missing.
  - **Preferred manual fix** (keeps your real diff) — set the baseline to the
    `main` commit for your installed version:
    ```bash
    # v6.3.1
    echo a2ed86231e097886f58e7fd0e5161648c6e6cfa3 > .sdd-sync-ref
    # v6.4.0
    echo 75551c3574eea3f54a92d044da2e1a92b4e9590c > .sdd-sync-ref
    ```
    For any other version, find it with
    `git log --oneline refs/loom-upstream/main | grep "Release v<your version>"`.
  - **Last resort — generic re-baseline.** ⚠️ This **adopts nothing**: it declares
    you already current, so every upstream change between your version and today
    is **skipped permanently** and never proposed again.
    ```bash
    git rev-parse refs/loom-upstream/main > .sdd-sync-ref
    ```
- **A stale `upstream` remote from an older clone.** Older versions added a
  pushable `upstream` remote. The current flow ignores it, but it's an unused
  push footgun — remove it (it is safe to do so):
  ```bash
  git remote remove upstream
  ```
- **Upstream URL not configured (custom fork).** Set it once:
  `LOOM_UPSTREAM_REPO="<owner>/<repo>"` in
  `.logic-loom/config/framework-upstream.conf`, or `export LOOM_UPSTREAM_URL=…`.
- **After adopting changes**, run `./.logic-loom/scripts/bash/constitutional-check.sh`
  and your test suite before committing.

> This guide describes the **only** supported update path. There is no merge-based,
> remote-tracking, or `git diff HEAD..upstream` workflow — those would risk merge
> conflicts and wrong-repo confusion, which this design deliberately removes.
