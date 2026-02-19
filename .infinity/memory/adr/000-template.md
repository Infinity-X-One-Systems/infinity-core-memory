# ADR-000: Architecture Decision Record Template

> **Infinity X One Systems — Infinity Core Memory**
> ADR Number: 000 | Status: Template | Date: YYYY-MM-DD

---

## Title

*Short noun phrase describing the architecture decision.*

---

## Status

One of: `Proposed` | `Accepted` | `Deprecated` | `Superseded by ADR-NNN`

---

## Context

*Describe the context and problem statement. What forces are at play? What is the technical, business, or organizational situation that necessitates this decision?*

---

## Decision Drivers

- *Driver 1: e.g., Need for deterministic, reproducible outputs*
- *Driver 2: e.g., Must not require proprietary tooling*
- *Driver 3: e.g., Must support offline-first operation*

---

## Considered Options

| Option | Description | Pros | Cons |
|--------|-------------|------|------|
| Option A | | | |
| Option B | | | |
| Option C | | | |

---

## Decision

**We chose Option X** because *[brief rationale]*.

---

## Consequences

### Positive
- *What becomes easier or better as a result of this decision?*

### Negative
- *What becomes harder or worse?*

### Neutral
- *What trade-offs are acceptable?*

---

## Implementation Notes

*Any important details about how this decision was or should be implemented.*

---

## Related Decisions

- [ADR-NNN](./NNN-title.md) — *Description of relationship*

---

## References

- *Link to external resources, research, or prior art*

---

*Record this ADR as an `agent.decision.recorded` event in `.infinity/memory/events/<YYYY-MM>.ndjson`.*
