# infinity-core-memory

> Enterprise-grade persistent memory, rehydration system, and governance-first context bootstrap for AI agents.

[![Memory Regeneration](https://github.com/Infinity-X-One-Systems/infinity-core-memory/actions/workflows/memory-update.yml/badge.svg)](https://github.com/Infinity-X-One-Systems/infinity-core-memory/actions/workflows/memory-update.yml)
[![Validate Contract](https://github.com/Infinity-X-One-Systems/infinity-core-memory/actions/workflows/validate-contract.yml/badge.svg)](https://github.com/Infinity-X-One-Systems/infinity-core-memory/actions/workflows/validate-contract.yml)

## Overview

**Infinity Core Memory** provides two complementary capabilities:

1. **Operator Context Contract** — A versioned, governance-first JSON contract that encodes org/repo/app identity so AI agents never need to ask for it again. Validated automatically on every PR via `validate-contract.yml`.

2. **Memory Snapshot System** — A repo-resident, deterministic, event-based memory system that supports "rehydration" for any AI agent (ChatGPT, GitHub Copilot including mobile, and others) via canonical entrypoints and automation.

## Quick Start

### Operator Context Contract

The contract at `contracts/operator-context/v1/context.json` encodes org/repo/app identity and governance rules. It is validated against `contracts/operator-context/v1/context.schema.json` on every PR.

**Fetch and lock the contract into any repo (PowerShell):**
```powershell
# Fetch latest contract, validate, write .infinity/CONTEXT.lock.json
.\tools\rehydrate-context.ps1 -TargetRepo "C:\repos\my-app"

# Dry run (validate only, no file write)
.\tools\rehydrate-context.ps1 -DryRun
```

**Validate a local contract:**
```powershell
.\tools\validate-context.ps1
.\tools\validate-context.ps1 -ContractPath "contracts/operator-context/v1/context.json" -Strict
```

### Generate Memory Snapshots

**Bash (Linux/macOS):**
```bash
bash scripts/memory_generate.sh
```

**PowerShell (Windows):**
```powershell
.\scripts\memory_generate.ps1
```

**Docker:**
```bash
docker compose -f .infinity/memory/docker-compose.yml up --build
```

### Rehydrate an AI Agent

**GitHub Copilot (VS Code):** Automatic — reads `.github/copilot-instructions.md`.

**ChatGPT / Copilot Mobile:**
```bash
bash scripts/rehydrate.sh --print
# Copy the output and paste into a new conversation
```

**Custom API Agent:**
```python
import json
with open(".infinity/memory/snapshots/latest.json") as f:
    snapshot = json.load(f)
# Use snapshot as system context
```

## Directory Structure

```
contracts/
└── operator-context/
    └── v1/
        ├── context.json          ← Versioned Operator Context Contract
        └── context.schema.json   ← JSON Schema for the contract

tools/
├── rehydrate-context.ps1         ← Fetch + validate + write CONTEXT.lock.json
└── validate-context.ps1          ← Validate contract against schema (fail loud)

.infinity/
├── ACTIVE_MEMORY.md          ← Auto-generated agent context (DO NOT EDIT)
├── AGENT_ENTRYPOINT.md       ← Canonical agent onboarding doc
└── memory/
    ├── events/               ← Append-only NDJSON event log
    ├── snapshots/            ← Generated snapshots (latest.json, latest.md)
    ├── schemas/              ← JSON Schema definitions
    ├── policies/             ← TAP governance, redaction, copilot-runtime
    ├── runbooks/             ← Regeneration, incident recovery, onboarding
    ├── Dockerfile            ← Docker-based generator
    └── docker-compose.yml    ← Compose for reproducible generation

scripts/
├── snapshot_builder.py       ← Core snapshot generation engine
├── memory_generate.sh/.ps1   ← Regeneration scripts
├── rehydrate.sh/.ps1         ← Rehydration scripts
└── requirements.txt          ← Python dependencies

.github/
├── copilot-instructions.md   ← Copilot auto-load instructions
└── workflows/
    ├── memory-update.yml         ← Memory regeneration
    ├── memory-health.yml         ← Continuous health monitoring
    └── validate-contract.yml     ← Contract schema + secret validation
```

## Governance: TAP Protocol

All decisions resolve in this order:

1. **Policy** — Documents in `.infinity/memory/policies/` override everything.
2. **Authority** — Explicit grants recorded as events.
3. **Truth** — Observable facts: code, logs, snapshots.

See [`.infinity/memory/policies/tap-governance.md`](.infinity/memory/policies/tap-governance.md).

## Key Constraints

- We **cannot** force proprietary clients (ChatGPT, Copilot mobile) to automatically load memory on login.
- Instead, artifacts are always **fresh**, **discoverable**, and **easy to paste/import**.
- **No secrets** are ever stored in memory artifacts — redaction is enforced at generation time.

## Documentation

| Document | Description |
|----------|-------------|
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | System architecture and component overview |
| [`SECURITY.md`](SECURITY.md) | Security policy, secret handling, vulnerability reporting |
| [`ROADMAP.md`](ROADMAP.md) | Planned evolution of the system |
| [`.infinity/AGENT_ENTRYPOINT.md`](.infinity/AGENT_ENTRYPOINT.md) | Full agent onboarding guide |
| [`.infinity/memory/policies/tap-governance.md`](.infinity/memory/policies/tap-governance.md) | TAP governance policy |
| [`.infinity/memory/policies/redaction.md`](.infinity/memory/policies/redaction.md) | Redaction policy |
| [`.infinity/memory/policies/copilot-runtime.md`](.infinity/memory/policies/copilot-runtime.md) | Copilot/agent runtime parity |
| [`.infinity/memory/runbooks/regeneration.md`](.infinity/memory/runbooks/regeneration.md) | Regeneration runbook |
| [`.infinity/memory/runbooks/incident-recovery.md`](.infinity/memory/runbooks/incident-recovery.md) | Incident recovery runbook |
| [`.infinity/memory/runbooks/onboarding.md`](.infinity/memory/runbooks/onboarding.md) | Agent onboarding runbook |