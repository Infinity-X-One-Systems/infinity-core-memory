# Roadmap — Infinity Core Memory

## Status: Active Development

This document tracks the planned evolution of the Infinity Core Memory system and the Operator Context Contract.

---

## ✅ PR 1 — Operator Context Bootstrap (current)

**Goal:** GitHub-native, governance-first context bootstrap so the Operator never has to repeat org/repo/app identity at the start of every chat.

**Deliverables:**
- [x] `contracts/operator-context/v1/context.json` — Versioned Operator Context Contract
- [x] `contracts/operator-context/v1/context.schema.json` — JSON Schema for the contract
- [x] `tools/rehydrate-context.ps1` — Fetch + validate + write `.infinity/CONTEXT.lock.json` (idempotent)
- [x] `tools/validate-context.ps1` — Validate local contract against schema (fail loud)
- [x] `.github/workflows/validate-contract.yml` — CI: schema validation + forbidden pattern/key scan
- [x] `README.md` — Updated with contract documentation
- [x] `ARCHITECTURE.md` — System architecture documentation
- [x] `SECURITY.md` — Security policy and secret handling rules
- [x] `ROADMAP.md` — This file

---

## 🔜 PR 2 — Automated Contract Refresh

**Goal:** Auto-populate `repositories.org` and `repositories.personal` lists from the GitHub API at generation time.

**Deliverables:**
- [ ] Extend `tools/rehydrate-context.ps1` to call the GitHub REST API and enumerate all org and personal repos
- [ ] Add `context_refresh` job to `memory-update.yml` to regenerate the contract on schedule
- [ ] Add `repository_dispatch` emission (`context.refreshed`) after successful refresh
- [ ] Update contract schema to add optional `fetched_at` and `repo_count` metadata fields

---

## 🔜 PR 3 — Cross-Repo Rollout

**Goal:** Deploy the context lock file to all org and personal repos.

**Repository:** `Infinity-X-One-Systems/infinity-orchestrator`

**Deliverables:**
- [ ] Workflow in `infinity-orchestrator` that listens for `repository_dispatch` `context.refreshed` and distributes `.infinity/CONTEXT.lock.json` to all repos in the contract
- [ ] Add `context.lock.written` event emission after successful distribution
- [ ] Update contract to track `distributed_at` and per-repo lock status

---

## 🔜 PR 4 — Agent Rehydration Integration

**Goal:** Enable any agent (Copilot, ChatGPT, custom) to consume the contract as a first-class context source.

**Deliverables:**
- [ ] Update `.github/copilot-instructions.md` to reference the contract as a session bootstrap source
- [ ] Add contract summary section to `.infinity/ACTIVE_MEMORY.md` template
- [ ] Update `scripts/snapshot_builder.py` to embed `CONTEXT.lock.json` into generated snapshots
- [ ] Add `agent.rehydration.requested` event emission when contract is consumed

---

## 🔜 PR 5 — Contract v2 Schema + OIDC Auth

**Goal:** Extend the contract for OIDC-based authentication and richer app inventory.

**Deliverables:**
- [ ] `contracts/operator-context/v2/context.schema.json` — v2 schema with `oidc_provider`, `app_inventory` fields
- [ ] Migration guide from v1 → v2
- [ ] Backward-compat validation: v1 contracts remain valid, v2 adds optional fields

---

## Governance

All roadmap items are subject to TAP Protocol review before implementation:
1. **Policy** check: does the change comply with `.infinity/memory/policies/`?
2. **Authority** check: is the change explicitly authorized?
3. **Truth** check: is the change consistent with current system state?

Breaking changes to published contract versions require a new version directory (e.g., `v2/`).
