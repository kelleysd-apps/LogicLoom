---
id: claude-md-trim
title: CLAUDE.md keeps only facts about this repo
purpose: CLAUDE.md carries repo facts and the current 7.0.0 policy summary; the directory tree, the .brain/ contract and the amendments doctrine live in .docs/ and .brain/README.md.
touches:
  - CLAUDE.md @template
  - .docs/architecture/loom-architecture.md @both
  - .brain/README.md @both
  - .logic-loom/templates/brain-readme-template.md @both
adds:
  - .docs/policies/project-amendments-policy.md @both
requires: []
safety: false
done-when:
  - "CLAUDE.md is not empty, still opens with a top-level heading, and no longer carries the annotated directory tree, the long .brain/ memory-backend text or the amendments doctrine, while pointing at where each now lives"
  - ".docs/architecture/loom-architecture.md has the Directory structure section"
  - ".docs/policies/project-amendments-policy.md exists and holds the amendments doctrine"
  - ".brain/README.md has the Where memory lives section"
check: claude-md-trim.check.sh
project-data: false
---

## What changed and why

`CLAUDE.md` is read at the start of every session, so every line in it costs
attention. Three long passages in it were reference material rather than
instructions: the annotated directory tree, the detailed `.brain/` and
memory-backend explanation, and the full statement of how project mandates are
adjudicated. They moved to places that are read on demand: the tree to
`.docs/architecture/loom-architecture.md`, the memory text to `.brain/README.md`
(under "Where memory lives"), and the amendments doctrine to a new page,
`.docs/policies/project-amendments-policy.md`. `CLAUDE.md` keeps a short
pointer under each of its existing headings, plus the current summary of the
policies that apply to this release.

This applies to template clones. In an install added into an existing project
your own `CLAUDE.md` is yours and is not touched.

## If you edited CLAUDE.md

Your edits are kept. Only the three passages above are replaced by their short
pointers; every heading and every line you added stays exactly as it is, and you
see the adapted file before anything is written.

## What a stock file looks like after

`CLAUDE.md` has its "Directory structure", "Project Knowledge Layer" and "Project
amendments" headings, each followed by two or three lines that name the page the
detail moved to, and no indented file tree. `.brain/README.md` has a "Where
memory lives" section and `.docs/policies/project-amendments-policy.md` opens
with the amendments doctrine.
