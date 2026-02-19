# TAP Governance Policy

> **Infinity X One Systems — Infinity Core Memory**
> Document type: Policy | Version: 1.0.0 | Status: Active

---

## Overview

The **TAP Protocol** (Truth → Authority → Policy) is the governing framework for all decisions made within the Infinity X One Systems ecosystem. Every agent, human operator, and automated system **must** resolve conflicts and ambiguities using the TAP order.

## Resolution Order

| Priority | Layer | Description |
|----------|-------|-------------|
| 1 (Highest) | **Policy** | Documented, versioned rules in `.infinity/memory/policies/`. Policy overrides all. |
| 2 | **Authority** | Explicit grants from a verified human operator or system owner. |
| 3 (Lowest) | **Truth** | Verifiable, observable facts: logs, code state, schema, snapshots. |

### Conflict Resolution Algorithm

1. Identify the conflicting inputs.
2. Determine which TAP layer each input belongs to.
3. Apply the highest-priority layer. If layers are equal, defer to the most recently updated document.
4. Log the resolution as a `tap.policy.enforced` event.

---

## Scope

This policy applies to:

- All AI agents (ChatGPT, GitHub Copilot, and third-party) interacting with this repository.
- All automation scripts and GitHub Actions workflows.
- All human operators with write access.
- All Docker containers spawned from this repository.

---

## Authority Grants

Authority is granted **explicitly** and **time-bound**. An authority grant must:

1. Be recorded as a `tap.authority.granted` event in `.infinity/memory/events/`.
2. Include: `actor.login`, `scope` (what the authority covers), `expires_at` (ISO 8601 or `null` for permanent).
3. Be revoked via a `tap.authority.revoked` event when expired or no longer valid.

**No implicit authority exists.** Absence of a grant means no authority.

---

## Policy Versioning

- All policies are versioned using semantic versioning (`MAJOR.MINOR.PATCH`).
- Breaking changes require a `MAJOR` version bump and a migration runbook.
- Policy changes must be committed via Pull Request, not direct push to `main`.

---

## Enforcement

| Violation | Response |
|-----------|----------|
| Agent bypasses Policy layer | Block action; log `tap.policy.enforced` with `action: blocked`. |
| Script pushes secrets to events | Redaction pipeline intercepts; log `tap.policy.enforced` with `action: redacted`. |
| Snapshot generated without schema validation | Build fails; no snapshot committed. |
| Direct push to `main` without PR | GitHub branch protection blocks; notify operator. |

---

## Out of Scope

- TAP does **not** govern external vendor platforms (GitHub, OpenAI, etc.) beyond what is configurable via their APIs.
- TAP does **not** replace legal or contractual obligations.

---

## References

- Redaction Policy: [`redaction.md`](./redaction.md)
- Copilot Runtime Parity: [`copilot-runtime.md`](./copilot-runtime.md)
- Regeneration Runbook: [`../runbooks/regeneration.md`](../runbooks/regeneration.md)
