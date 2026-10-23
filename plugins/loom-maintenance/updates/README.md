# Improvement notes

This folder is the content `/update-loom` offers. It is owned by LogicLoom
upstream: a copy that differs from upstream is replaced, never merged, so an
adopter cannot edit a safety note away. Nothing here is project data.

## Layout

```
updates/
  README.md               this file (documentation; the linter skips it)
  BUNDLE.sha256           generated: hashes of the updater itself (see below)
  <release>/              one folder per release, e.g. 7.0.0
    <id>.md               the note: frontmatter plus a plain-language body
    <id>.check.sh         the check the note names (POSIX sh + awk)
```

## What a note is

One note is one purpose, written for the developer who has to say yes or no to
it, not one file and not one commit. The frontmatter keys are `id`, `title`,
`purpose`, `touches`, `adds`, `removes`, `requires`, `safety`, `done-when`,
`check` and `project-data`, plus the optional `pattern`, `may-drop-headings`
and `relaxes`. Every list is block form. A `touches`, `adds` or `removes` row may
end in `@both`, `@template` or `@adopted` (the default is `@both`). The body has
`## What changed and why` and `## What a stock file looks like after`; a
`project-data: true` note instead has `## What this note may claim` and
`## Example`. The linter is the authority on every rule:

    sh plugins/loom-maintenance/scripts/updates-lint.sh

## The rule for contributors

Every change an adopter would see ships a note with a check that can fail, and a
planted-defect fixture proving it does:

1. `<release>/<id>.md` and `<release>/<id>.check.sh`. The check reads the tree at
   `REPO_ROOT` (the working directory too), reads JSON only through
   `${UPDATE_TOOLS:-$REPO_ROOT/plugins/loom-maintenance/scripts}/json-flat.sh`,
   writes only under `$TMPDIR`, and runs only `git show|ls-tree|cat-file|rev-parse`.
   Exit 0 means the purpose holds (a last line `skip=<reason>` means not
   applicable in this copy); non-zero ends with one line `hint=<plain sentence>`.
2. `tests/fixtures/update-notes/<id>/tree/` holding only the files that plant the
   defect (overlaid on a copy of the template tree), and optionally `delete`
   (paths to remove first) and `base` (`template`, `sanitized` or `adopted`).
3. Run `sh tests/contract/test_update_notes.sh`. It runs each check in the
   template, sanitized and adopted trees (all must hold or skip, at least one
   really passing) and then against the planted defect (must fail with a hint).
4. Regenerate the bundle (below) and commit it with the note.

Adopted copies have no root `CLAUDE.md`, no `tests/` and no `.github/`; a check
about those files must `skip=` there.

## The bundle

`BUNDLE.sha256` lists exactly what a 6.x copy has to accept first so that
`/update-loom` works: the engine and its tools, the skill, the command and its
stub, the two helper agents, the retired-plugin list, the channel map, and every
file in this folder except the manifest itself. `update-loom.sh --status` reads
it and prints `bundle=complete` or names what is missing. It is generated:

    sh .logic-loom/scripts/bash/build-update-bundle.sh --write   # regenerate
    sh .logic-loom/scripts/bash/build-update-bundle.sh --check   # exit 1 if stale

Adding or editing a note, a check or any bundle member makes it stale;
`tests/contract/test_update_bundle.sh` fails until it is regenerated.
