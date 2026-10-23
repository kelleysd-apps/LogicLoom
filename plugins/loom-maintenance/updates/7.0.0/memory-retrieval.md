---
id: memory-retrieval
title: Memory search ranks by relevance and reads the wiki
purpose: The memory search scores a file by how many of your question's keywords it matches (density only breaks ties), and both search backends read the distilled wiki and follow your configured memory location, so unrelated snippets stop being injected at full score.
touches:
  - plugins/loom-memory/lib/keyword-backend.sh @both
  - plugins/loom-memory/lib/bm25-search.sh @both
  - tests/contract/test_memory_search.sh @template
adds:
  - tests/contract/test_keyword_backend_scoring.sh @template
requires: []
safety: false
done-when:
  - "plugins/loom-memory/lib/keyword-backend.sh scores each file by distinct matched keywords over query keywords and reports that coverage as the score"
  - "plugins/loom-memory/lib/keyword-backend.sh and plugins/loom-memory/lib/bm25-search.sh both search .brain/wiki"
  - "both scripts find your memory location through resolve-memory-backend.sh"
  - "both scripts parse as bash"
check: memory-retrieval.check.sh
project-data: false
---

## What changed and why

Every prompt you send is matched against your project memory and the best snippets
are added to the assistant's context. The keyword search ranked a file by how often
one keyword appeared in it, so a file that repeated a single common word scored 1.0
and unrelated policy text was injected on almost every prompt.

The search now asks a different question: how many of the keywords in your prompt
does this file contain. A file that matches four of six keywords scores about 0.67
whatever its length. How often the words appear only orders files with the same
coverage, and it can never lift a result over the confidence threshold. Both search
backends (the keyword one and the BM25 one) also read the distilled `.brain/wiki`
pages and look for memory where your project configured it, instead of a fixed path,
so what your team has written up is actually found.

Search results are advisory context, so a wrong rank costs relevance, never safety.

## If you changed these files

Both are shell libraries LogicLoom owns. If you edited one the update holds it and
an adapter brings the scoring and the wiki search into your version.

## What a stock file looks like after

`keyword-backend.sh` collects hits per keyword, groups them per file, computes
`coverage` as matched keywords over total keywords, and passes `$coverage` (not the
density-based sort key) to the result formatter. Its search paths include
`.brain/wiki`. `bm25-search.sh` names `.brain/wiki` in its search scope and resolves
the memory directory through `resolve-memory-backend.sh`.
