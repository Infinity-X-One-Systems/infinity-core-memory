# Architecture — Infinity Core Memory

## Overview

**Infinity Core Memory** is a GitHub-native, governance-first memory and context bootstrap system. It provides deterministic, event-based memory snapshots and an **Operator Context Contract** that eliminates the need to repeat org/repo/app identity at the start of every agent session.

---

## System Components

### 1. Operator Context Contract (`contracts/`)

The canonical source of operator identity and governance rules.

```
contracts/
└── operator-context/
    └── v1/
        ├── context.json          ← Versioned contract (populated by rehydrate-context.ps1)
        └── context.schema.json   ← JSON Schema — validates every contract write
```

**Contract fields:**

| Field | Purpose |
|-------|---------|
| `schema_version` | Contract schema version (semver) |
| `generated_at` | ISO 8601 UTC timestamp of last generation |
| `operator_login` | GitHub personal account (`InfinityXOneSystems`) |
| `org_login` | GitHub org (`Infinity-X-One-Systems`) |
| `canonical_app` | GitHub App identifier (`app/infinity-orchestrator`) |
| `repositories.org` | Org repo inventory (slug, id, url, status) |
| `repositories.personal` | Personal repo inventory |
| `governance` | TAP protocol, operational rules, forbidden patterns/keys |
| `repository_dispatch` | Cross-repo event type registry |

**Versioning:** The contract path includes a version segment (`v1/`, `v2/`). Breaking schema changes require a new version directory. Existing versions are immutable once published to `main`.

---

### 2. Memory Snapshot System (`.infinity/`)

Append-only, event-driven snapshot engine.

```
.infinity/
├── ACTIVE_MEMORY.md          ← Auto-generated compact agent context
├── AGENT_ENTRYPOINT.md       ← Canonical agent onboarding doc
└── memory/
    ├── events/               ← Append-only NDJSON event log
    ├── snapshots/            ← Generated snapshots (latest.json, latest.md)
    ├── schemas/              ← JSON Schema: event.schema.json, snapshot.schema.json
    ├── policies/             ← TAP governance, redaction, copilot-runtime
    ├── runbooks/             ← Regeneration, incident recovery, onboarding
    ├── adr/                  ← Architecture Decision Records
    └── docker-compose.yml    ← Reproducible generation via Docker
```

Core engine: `scripts/snapshot_builder.py`

---

### 3. Helper Tools (`tools/`)

PowerShell scripts for idempotent contract management.

| Script | Purpose |
|--------|---------|
| `tools/rehydrate-context.ps1` | Fetch latest contract from GitHub, validate against schema, write `.infinity/CONTEXT.lock.json` to a target repo |
| `tools/validate-context.ps1` | Validate a local `context.json` against `context.schema.json`; fail loud on errors |

---

### 4. GitHub Actions Workflows (`.github/workflows/`)

| Workflow | Trigger | Purpose |
|----------|---------|---------|
| `memory-update.yml` | push/PR/schedule | Regenerate memory snapshots |
| `memory-health.yml` | schedule (4h) | Health monitoring: staleness, schema drift, secret leak |
| `validate-contract.yml` | PR/push to `contracts/` | Validate contract JSON against schema; scan for forbidden patterns/keys |

---

## Data Flow

```
Operator / CI
     │
     ▼
tools/rehydrate-context.ps1
     │  (fetches + validates + locks)
     ▼
contracts/operator-context/v1/context.json
     │
     ▼
.github/workflows/validate-contract.yml  ← runs on every PR
     │  (schema validation + secret scan)
     ▼
.infinity/CONTEXT.lock.json              ← written into consuming repo
     │
     ▼
Consuming agent / workflow
```

---

## TAP Protocol (Governance)

All architectural decisions resolve in this order:

1. **Policy** — `.infinity/memory/policies/` overrides everything.
2. **Authority** — Explicit grants recorded as append-only events.
3. **Truth** — Observable facts: code, logs, snapshots, contract files.

See [`.infinity/memory/policies/tap-governance.md`](.infinity/memory/policies/tap-governance.md).

---

## Scalability Hooks

- **Contract versioning:** New contract shape → new `v2/` directory, no breakage to existing consumers.
- **`repository_dispatch` events:** `context.refreshed`, `context.validated`, `context.lock.written` — consuming repos can trigger pipelines on these events.
- **Schema validation:** `context.schema.json` is the single source of truth for contract shape; schema changes are automatically validated in CI.
- **Idempotent tooling:** `rehydrate-context.ps1` and `validate-context.ps1` are safe to run multiple times without side effects.

---

## Key Constraints

- No secrets are ever stored in contracts or snapshots — redaction enforced at generation time.
- All changes to `main` go through a pull request with passing CI.
- Contract files at a published version path are immutable (create `v2/` for changes).
