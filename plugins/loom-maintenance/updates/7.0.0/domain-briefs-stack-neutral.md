---
id: domain-briefs-stack-neutral
title: Domain briefs no longer assume a React/Next web app, and your own briefs survive updates
purpose: The seven domain briefs are stack-neutral, and get_domain_brief appends a project overlay from .logic-loom/domain-briefs/<domain>.md after the shipped text, so a project describes its own stack without editing shipped files.
touches:
  - plugins/loom-governance/domain-briefs/backend.md @both
  - plugins/loom-governance/domain-briefs/database.md @both
  - plugins/loom-governance/domain-briefs/devops.md @both
  - plugins/loom-governance/domain-briefs/frontend.md @both
  - plugins/loom-governance/domain-briefs/performance.md @both
  - plugins/loom-governance/domain-briefs/security.md @both
  - plugins/loom-governance/domain-briefs/testing.md @both
  - .logic-loom/scripts/bash/common.sh @both
  - .docs/policies/file-structure-policy.md @both
adds:
  - .logic-loom/domain-briefs/.gitkeep @both
  - .logic-loom/domain-briefs/README.md @both
requires: []
safety: false
done-when:
  - ".logic-loom/scripts/bash/common.sh get_domain_brief reads .logic-loom/domain-briefs/<domain>.md and emits it after the shipped brief"
  - "none of the seven shipped domain briefs names React, Next.js or a src/components, src/pages or *.tsx file layout"
  - ".logic-loom/domain-briefs/README.md exists and explains the overlay"
check: domain-briefs-stack-neutral.check.sh
project-data: false
---

## What changed and why

The seven domain briefs that swarm and team workers read (frontend, backend,
database, testing, devops, performance, security) used to assume a React or
Next.js web app, down to file-ownership globs like `src/components/**`. In a
mobile app, a CLI or a backend service that guidance was wrong. The shipped
briefs now describe each domain without naming a framework or a file layout.

To say what your project actually uses, add `.logic-loom/domain-briefs/<domain>.md`.
`get_domain_brief` in `common.sh` adds it after the shipped text, word for word,
so your wording comes last. Nothing under `plugins/` needs editing, which means
the next update cannot collide with you.

## If you edited a shipped brief

Your edit now conflicts with the new neutral text. Move what you wrote into the
overlay file for that domain and let the update take the shipped brief as is.

## What a stock file looks like after

The briefs carry no framework names, `get_domain_brief` has an overlay step after
the shipped brief is printed, and `.logic-loom/domain-briefs/README.md` explains
the overlay folder.
