---
name: personal-notes
description: Search and read the user's personal notes in ~/second-brain with the qmd CLI. Use when the user refers to their notes, past decisions, projects, or asks what they wrote or decided earlier.
---

# Personal notes

Notes are in `~/second-brain`. Search with the `qmd` CLI (it is a CLI, not an MCP server):

```
qmd query "<question>"    semantic search; finds notes even when the words differ
qmd search "<keywords>"   keyword search (BM25)
qmd get <file>            open a note
```

Fall back to grep or find only when qmd finds nothing.

`~/second-brain/4. Archive/` is inherited material, not the user's notes. Never cite it as evidence.
Read `~/second-brain/CLAUDE.md` before writing a note there; note titles and bodies are in Korean.
