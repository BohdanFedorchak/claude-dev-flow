---
paths:
  - "src/db/**"
  - "migrations/**"
---

# Database rules

Loads only when a matching file is read, and may be dropped by compaction:
hard rules also live in CLAUDE.md.

- Schema changes go through a migration file; never edit an applied one.
- Queries live in repositories; a use case never builds SQL.
- Every list query has an explicit `ORDER BY`.
- Integration tests use the real database, one tag per test file.

Details: read `docs/db.md` section 2 (migrations) before adding a table.
