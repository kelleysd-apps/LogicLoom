# Known Issues

Active and recently-resolved issues that affect projects built from LogicLoom.
For the full update mechanics see `.docs/guides/FRAMEWORK_SYNC_GUIDE.md`.

---

## Plugins removed upstream stayed in your tree with no notice

**Status:** FIXED in **v7.0.0**.
**Affects:** every project installed before the plugin it held was retired
upstream (any `sdd-*` plugin renamed, folded, or removed before v6.2.0, and
every future retirement going forward).

**Symptom** — `/update-framework` never mentioned that a plugin you were
still holding had been renamed, folded into a domain brief, replaced by a
native Claude Code feature, or removed outright. The directory sat in
`plugins/` indefinitely, invisible to the update flow.

**Cause** — `extract-proposals.sh` only ever diffs upstream's *own* history
against your sync point; a plugin's removal from upstream never produced a
proposal for a customer who already held a copy of it, because there was
nothing left upstream to diff against.

**Fix** — `/update-loom` ships one improvement note per family of retired
plugins. Each note names the plugins it covers and carries a check that looks
for them in your copy, so it is offered only when you still hold one. You
choose to remove the plugin, keep it as your own, or skip the note. The list
of retired plugin names lives in `.logic-loom/config/retired-plugins.txt`.

---

## Adopted installs never received updates to files added by `/update-framework`

**Status:** FIXED in **v7.0.0**.
**Affects:** every `npx logicloom init` install (6.6.0+) that accepted a
`clean-add` proposal through `/update-framework`.

**Symptom** — later upstream edits to a file that `/update-framework` had
added to your repository never appeared as a proposal again; the only trace
was a `Suppressed: … not-installed-here` count on stderr.

**Cause** — the adopt receipt's `wrote` list, which the proposal filter
checks, was written only by the `npx logicloom init` installer itself.
Applying an accepted `clean-add` through `/update-framework` wrote the file
to disk but never recorded it in the receipt, so every later upstream change
to that path looked like a file the adopter never owned.

**Fix** — `/update-loom` does not use that filter or the receipt's `wrote`
list. It works out each improvement from the files in your copy, so a file
counts as yours to update whichever tool put it there. Run `/update-loom` and
the updates you were missing are offered as ordinary improvements.

---

## `/update-framework` stops at the start: the update pointer is wrong or missing

Three situations end the same way, with no update at all. Each one has a manual
repair below, and each one has a shortcut: from 7.0.0 on, run
`npx logicloom@7 update-bootstrap` in your project. It installs only the
updater and records where you are, so `/update-loom` can take it from there.
That command ships with 7.0.0; until then, use the steps below. Once the updater
is in place, `/update-loom` does the rest.

Find which one you have:

```bash
cat .sdd-sync-ref
```

| What you see | Section |
|---|---|
| `cat: .sdd-sync-ref: No such file or directory` | 1 — missing pointer |
| `c6092b0862562f306769ce742be5665fa0827c10` | 2 — the `c6092b0` tag clones |
| `6c4c42067161bf77e3e1af0ff91691319bd2fbdc` or `c6d040f36ecb6ef4a5365e9434b4e31dc741e4ac` | 3 — v6.3.1 / v6.4.0 (fixed automatically from v6.4.1) |

### 1. `.sdd-sync-ref` is missing

**Affects:** a fork or copy that deleted the file, or an adopted install that
never received one.

**Symptom** — `/update-framework` sets its baseline to the current upstream
tip, adopts nothing, and tells you to run it again later. Every change made
before that moment is skipped, so it can never bring you up to date.

**Fix, step by step**

1. Work out which LogicLoom version you have. The first line of `CHANGELOG.md`
   in your copy, or `"version"` in `package.json`, usually says. If you cannot
   tell, pick the oldest version you might have; you will be offered a few
   changes you already have, and your files are never overwritten unseen.
2. Fetch upstream history into a local ref (this adds no remote):

   ```bash
   git fetch "$(sed -n 's/^LOOM_UPSTREAM_URL=//p' .logic-loom/config/framework-upstream.conf | tr -d '"')" main:refs/loom-upstream/main
   ```

   If that line prints nothing, open `.logic-loom/config/framework-upstream.conf`
   and use the URL it names.
3. Find the `main` commit for your version:

   ```bash
   git log --oneline refs/loom-upstream/main | grep "Release v<your version>"
   ```

4. Write that commit's full SHA into `.sdd-sync-ref`:

   ```bash
   git rev-parse <short-sha> > .sdd-sync-ref
   ```

5. Run `/update-framework` (6.x) or `/update-loom` (7.x).

Or skip all of this: `npx logicloom@7 update-bootstrap`.

### 2. `.sdd-sync-ref` is `c6092b0…` (v6.3.0, v6.4.1, v6.5.0 tag clones)

**Affects:** projects cloned from the **v6.3.0**, **v6.4.1** or **v6.5.0** tags.
Those three tags were stamped with `c6092b0862562f306769ce742be5665fa0827c10`,
a commit that exists only on the maintainers' development branch and never on
public `main`.

**Symptom** — `/update-framework` exits 3 and prints:

```
ERROR: .sdd-sync-ref (c6092b0862562f306769ce742be5665fa0827c10) is NOT reachable from upstream main.
```

The updater does not recognise this value, so you cannot adopt any change.

**Fix, step by step** — set `.sdd-sync-ref` to the public `main` commit for the
version you cloned. These three commits hold exactly the same files as the tags,
apart from the pointer itself:

| Your tag | Write this SHA |
|---|---|
| v6.3.0 | `c237722f22ceeb5cb0239f9364a8a9d14589c1a1` |
| v6.4.1 | `3d17c3992c4763b3e7a8660b0442cfe1475bc485` |
| v6.5.0 | `de14e4c012b01917356c7dae39de4c337ca08326` |

1. Check the tag you cloned. If unsure, `git describe --tags` or the top of
   `CHANGELOG.md` says.
2. Write the matching line:

   ```bash
   echo c237722f22ceeb5cb0239f9364a8a9d14589c1a1 > .sdd-sync-ref   # v6.3.0
   echo 3d17c3992c4763b3e7a8660b0442cfe1475bc485 > .sdd-sync-ref   # v6.4.1
   echo de14e4c012b01917356c7dae39de4c337ca08326 > .sdd-sync-ref   # v6.5.0
   ```

   Run only the one line for your version.
3. Run `/update-framework` again. You are offered every change made upstream
   since your version. Once the new updater arrives, `/update-loom` takes over.

Or skip all of this: `npx logicloom@7 update-bootstrap`.

### 3. `.sdd-sync-ref` is `6c4c420…` or `c6d040f…` (v6.3.1 and v6.4.0)

**Status:** FIXED in **v6.4.1** (repair is automatic from that version on).
**Affects:** projects installed from **v6.3.1** and **v6.4.0**.

**Symptom** — same as above: `/update-framework` exits 3 with
"`.sdd-sync-ref` is NOT reachable from upstream main".

**Cause** — those two release PRs were squash-merged (branch protection required
linear history, so a merge commit was impossible). The baseline they shipped
points at a commit that only ever existed on the release branch. The release
process has been fixed.

**Recommended fix (keeps the correct diff)**

| Your version | Bad SHA (what you have) | Correct SHA (what to write) |
|---|---|---|
| v6.3.1 | `6c4c42067161bf77e3e1af0ff91691319bd2fbdc` | `a2ed86231e097886f58e7fd0e5161648c6e6cfa3` |
| v6.4.0 | `c6d040f36ecb6ef4a5365e9434b4e31dc741e4ac` | `75551c3574eea3f54a92d044da2e1a92b4e9590c` |

```bash
# v6.3.1
echo a2ed86231e097886f58e7fd0e5161648c6e6cfa3 > .sdd-sync-ref
# v6.4.0
echo 75551c3574eea3f54a92d044da2e1a92b4e9590c > .sdd-sync-ref
```

Then re-run `/update-framework`. If you are already on the 6.4.1+ updater it
recognises both bad values, rewrites the pointer itself, prints a one-line
notice, and continues.

### Last resort for any of the three (skips changes)

```bash
git rev-parse refs/loom-upstream/main > .sdd-sync-ref
```

This re-baselines to today's upstream tip and **adopts nothing**: every upstream
change between your version and now is skipped permanently and will never be
proposed by `/update-framework`. Only use it if you cannot identify your
version's `main` commit and cannot run `npx logicloom@7 update-bootstrap`.
