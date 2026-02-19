# ADR-002: PR-Based Memory Updates with Direct-Push Override

> **Infinity X One Systems — Infinity Core Memory**
> ADR Number: 002 | Status: Accepted | Date: 2026-02-19

---

## Title

Default to PR-based memory snapshot updates; allow direct-push via repository variable.

---

## Status

**Accepted**

---

## Context

The memory regeneration GitHub Actions workflow must commit updated snapshots back to the repository. Two strategies exist: commit directly to `main`, or open a Pull Request.

The choice involves a trade-off between freshness (direct push is faster) and safety (PRs enable review and protect branch history).

---

## Decision Drivers

- **Safety first**: Branch protection on `main` is a best practice.
- **Auditability**: PRs provide review history for memory changes.
- **Flexibility**: Power users running solo repos may want direct push.
- **Default secure**: New deployments should default to the safer option.

---

## Considered Options

| Option | Description | Pros | Cons |
|--------|-------------|------|------|
| **PR-based (default)** | Workflow opens a PR; human or auto-merge closes it | Safe, auditable, reviewable | Adds latency; requires auto-merge or manual merge |
| Direct push | Workflow commits directly to `main` | Immediate freshness | Bypasses branch protection; no review |
| Hybrid | Direct push for schedule/push; PR for manual | Best of both | Complex; harder to reason about |

---

## Decision

**PR-based is the default**. Direct push is available via the `MEMORY_DIRECT_PUSH=true` repository variable for trusted deployments. This keeps the default safe while offering an escape hatch for power users.

---

## Consequences

### Positive
- Safe for all repository configurations.
- Memory changes are visible and reviewable.
- Easy to enable auto-merge on the `memory` label for hands-free operation.

### Negative
- Memory freshness depends on PR merge latency (mitigated by auto-merge).
- Requires `pull-requests: write` permission in the workflow.

---

## Implementation Notes

Configure GitHub Actions auto-merge on PRs labeled `memory` for near-zero latency:
```bash
gh pr merge --auto --squash --subject "chore: memory update"
```
Or set `MEMORY_DIRECT_PUSH=true` as a repository variable for direct-push mode.
