# `.cortex/` — this project's knowledge layer

This folder is the project's own slice of Cortex: what the project knows, why
decisions were made, and where each claim came from. It is self-contained. The
project works without Cortex installed anywhere else, and nothing outside this
repo is needed to read it.

This file is the contract. It is owned by the Cortex starter (kept in the AI OS
repo at `cortex/starter/`) and is replaced when `CORTEX-VERSION` goes up. Put
project-specific guidance in `README.md`, which the installer never overwrites.

## Layout

| Folder | What goes in it | Who writes it |
|---|---|---|
| `raw/` | Originals, kept as they arrived: research output, exported chats, review verdicts, meeting notes. Never edited after capture. | Anyone, any agent |
| `wiki/` | Distilled pages, one topic per page, each claim traceable to something in `raw/` or to a commit. | The project's distill step |
| `memory/` | Agent working memory for this project. | Agents |

A folder is created the first time there is something to put in it.

## The only interface to the centre

A person's main Cortex reads **committed pages under `wiki/`** and nothing else.
It reads them from git history, not from unsaved work, and it never changes
anything the project's own people or tools wrote. The one thing it may add is
described under "First-time indexing" below. So:

- Knowledge that should travel goes in `wiki/` and gets committed.
- Anything in `raw/` and `memory/` stays in the project.

## Page format (`wiki/**/*.md`)

```markdown
---
title: <what the page is about>
type: concept | decision
scope: private | shareable | client:<name>
date-created: YYYY-MM-DD
tags: []
sources: []        # where each claim came from: a path in this repo (with a commit), a file in raw/, or a URL
---

<the page: what is true, why, and where it came from>
```

- `decision` pages say what was decided, by whom, when, and why, including the
  options that were rejected. Decisions made by other people on the project
  belong here too: this is the project's history, not one person's.
- `scope` says how far the page may travel. `client:<name>` pages are never
  sent to an outside AI service. A page with no `scope` is treated as `private`.
- One fact lives in one place. Link to a page rather than restating it.

## First-time indexing

When a project is first connected, Cortex's daily pass can sweep the project's
own documents and commit history and write the first pages into `wiki/`, a batch
per day, logging each batch in `INDEX-LOG.md`. Its pages are all named
`ix-<topic>.md`, so they are easy to tell apart; it only adds or extends those and
never edits anyone else's. How those pages are kept is the owner's choice per
project: committed locally on whatever branch is checked out (never pushed by
Cortex), or kept on one machine and hidden from git. Which branches carry them,
and whether a release strips them, is the project's decision.

## What this folder is not

A file belongs outside `.cortex/` when something resolves its exact path: a
hook parses it, a script reads it as data, or a workflow requires it there.
