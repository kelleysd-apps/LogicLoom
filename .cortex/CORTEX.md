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
It reads them from git history, never from the working tree, and never writes
into this repo. So:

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
---

<the page: what is true, why, and where it came from>
```

- `decision` pages say what was decided, by whom, when, and why, including the
  options that were rejected. Decisions made by other people on the project
  belong here too: this is the project's history, not one person's.
- `scope` says how far the page may travel. `client:<name>` pages are never
  sent to an outside AI service. A page with no `scope` is treated as `private`.
- One fact lives in one place. Link to a page rather than restating it.

## What this folder is not

A file belongs outside `.cortex/` when something resolves its exact path: a
hook parses it, a script reads it as data, or a workflow requires it there.
