# ADR-001: Event-Based Append-Only Memory with NDJSON

> **Infinity X One Systems — Infinity Core Memory**
> ADR Number: 001 | Status: Accepted | Date: 2026-02-19

---

## Title

Use append-only NDJSON event log as the source of truth for agent memory.

---

## Status

**Accepted**

---

## Context

We need a persistent memory system for AI agents that:
- Works across multiple agent types (GitHub Copilot, ChatGPT, custom agents)
- Can be stored in a git repository without conflicts
- Is human-readable and auditable
- Supports deterministic snapshot generation
- Never requires a running database
- Works offline and in CI/CD

The fundamental challenge: AI agents have no native long-term memory between sessions. We need a system that externalizes memory into the repository itself.

---

## Decision Drivers

- **No external dependencies**: Memory must work with zero infrastructure beyond git and Python.
- **Deterministic**: Same inputs must always produce same outputs (for CI reproducibility).
- **Auditable**: Every memory state must be traceable to specific events.
- **Offline-first**: Works without internet access or cloud services.
- **Append-only**: History is immutable; this prevents data loss and enables audit trails.
- **Git-friendly**: Text format that diffs cleanly and merges without conflicts.

---

## Considered Options

| Option | Description | Pros | Cons |
|--------|-------------|------|------|
| **NDJSON Event Log** | Append-only newline-delimited JSON files per month | Auditable, git-friendly, no deps, offline | Requires snapshot builder to aggregate |
| SQLite | Embedded relational DB | Rich queries, ACID | Binary format, git-unfriendly, requires migration |
| JSON single file | Single growing JSON file | Simple | Merge conflicts, no audit trail, poor performance |
| Markdown only | Human-edited Markdown | Human-readable | Not machine-parseable, no schema, error-prone |
| External service | Firebase, DynamoDB, etc. | Real-time, scalable | Requires internet, credentials, and infrastructure |

---

## Decision

**We chose NDJSON Event Log** because it uniquely satisfies all decision drivers simultaneously. Each line is an independent, schema-validated JSON object. Files are named `YYYY-MM.ndjson` (monthly partitioning) for natural organization. The snapshot builder aggregates all files into deterministic snapshots.

---

## Consequences

### Positive
- Zero infrastructure required; works anywhere git and Python exist.
- Every state is reproducible from the event log.
- Events are human-readable and auditable.
- Monthly file naming creates natural archiving.
- Schema validation prevents data corruption.
- Append-only design prevents history loss.

### Negative
- Requires a snapshot builder step to aggregate events into queryable form.
- Snapshots must be regenerated when events are added (automated via git hooks and CI).
- Monthly files will grow over time (mitigated by archiving old months).

### Neutral
- Events are ordered by timestamp within files, but cross-file ordering relies on file naming.

---

## Implementation Notes

- Event files live in `.infinity/memory/events/YYYY-MM.ndjson`.
- Each line is a single JSON object conforming to `event.schema.json`.
- The snapshot builder in `scripts/snapshot_builder.py` processes all files sorted by filename.
- Events must never be modified or deleted (append-only contract).
- Snapshot artifacts are committed to the repository for agent consumption.

---

## Related Decisions

- Future ADR: Snapshot retention strategy (how many months to keep in active memory)
- Future ADR: Cloud sync strategy for off-repo backup

---

## References

- [NDJSON specification](http://ndjson.org/)
- [Event sourcing pattern](https://martinfowler.com/eaaDev/EventSourcing.html)
- `.infinity/memory/schemas/event.schema.json`
- `scripts/snapshot_builder.py`
