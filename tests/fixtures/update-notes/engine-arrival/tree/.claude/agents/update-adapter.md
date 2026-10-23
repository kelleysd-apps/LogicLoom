---
name: update-adapter
description: A helper that wrongly carries write tools (planted defect for the engine-arrival check).
model: sonnet
tools:
  - Read
  - Write
  - Edit
---

This planted file declares tools that can write. The check must fail on it.
