# ADR-003: Cross-Repository Memory Broadcast and Sync

**Status:** Accepted  
**Date:** 2026-02-19  
**Deciders:** Infinity X One Systems — Infinity Core Team  
**Tags:** `cross-repo`, `sync`, `broadcast`, `enterprise`

---

## Context

The Infinity Core Memory system is the single source of truth for all Infinity X One
Systems AI agents. However, the system was initially scoped to a single repository.
For agents operating across multiple repositories (personal repos, org repos, sub-projects),
they had no automated mechanism to receive updated memory snapshots without manually
cloning or visiting the core memory repository.

### Requirements

1. All repositories in `Infinity-X-One-Systems` org must receive memory updates automatically.
2. Personal developer repositories should be able to opt in to receive broadcasts.
3. Local developer machines already covered by git hooks and shell profile (ADR-001).
4. The broadcast mechanism must not require changes to secrets or infrastructure of target repos.
5. Idempotent — running the broadcast twice must not cause duplicate processing.

---

## Decision

### Mechanism: GitHub `repository_dispatch` Broadcasting

We use GitHub's `repository_dispatch` API to fan out a `infinity-memory-sync` event
to all non-archived repositories in the `Infinity-X-One-Systems` organization.

**Workflow:** `.github/workflows/memory-broadcast.yml`

This workflow:
1. Enumerates all org repos via `gh repo list`.
2. Excludes this repo (source) and any explicitly excluded repos.
3. Dispatches `POST /repos/{owner}/{repo}/dispatches` with payload:
   ```json
   {
     "event_type": "infinity-memory-sync",
     "client_payload": {
       "memory_repo": "Infinity-X-One-Systems/infinity-core-memory",
       "snapshot_ref": "<git-sha>",
       "snapshot_url": "<raw-github-url>",
       "active_memory_url": "<raw-github-url>"
     }
   }
   ```
4. Target repos listen for `repository_dispatch` with `types: [infinity-memory-sync]`
   via a receive workflow (template provided in `docs/memory-receive-template.yml`).

### Trigger Chain

```
push to main (events/** or scripts/**)
    → memory-update.yml (regenerate snapshots, create PR)
        → PR auto-merged (memory-auto-merge.yml)
            → memory-broadcast.yml (dispatch to all org repos)
                → each target repo: receive workflow (downloads latest.json)
```

### Sync Artifacts

The following files are considered the canonical sync artifacts:
- `.infinity/ACTIVE_MEMORY.md` — Agent context (Markdown)
- `.infinity/memory/snapshots/latest.json` — Machine-readable snapshot
- `.infinity/memory/snapshots/latest.md` — Human-readable snapshot

---

## Alternatives Considered

### Alt 1: Git Submodule in Every Repo

Each org repo adds `infinity-core-memory` as a git submodule.

**Rejected because:**
- Requires maintenance on every repo update.
- Submodule upgrades are not automatic.
- Increases clone size of every project unnecessarily.
- Fragile in CI environments.

### Alt 2: NPM/pip Package Publishing

Publish memory artifacts as a versioned package.

**Rejected because:**
- Overkill for the use case (reading 3 markdown/JSON files).
- Adds a release pipeline with manual version bumping.
- Package registries add latency vs. raw GitHub URLs.

### Alt 3: Shared GitHub Actions Reusable Workflow (Pull Model)

Target repos call a reusable workflow that fetches from the memory repo on demand.

**Rejected as primary mechanism** (it's useful as a complementary approach) because:
- Pull model requires every repo to be modified to call the reusable workflow.
- Push model (dispatch) is more automatic once the receive workflow is installed.

### Alt 4: Polling (Scheduled workflow in every repo)

Every repo runs a scheduled workflow to check for memory updates.

**Rejected because:**
- GitHub Actions has rate limits on scheduled workflows (each repo consumes quota).
- Event-driven dispatch is lower-latency and more resource-efficient.

---

## Consequences

### Positive

- **Zero-latency propagation:** All org repos get the latest memory within minutes of a merge.
- **Opt-in for external repos:** Non-org repos can add the receive workflow to join the network.
- **No changes to target repos required** for the broadcast itself — only the receive workflow needs installation.
- **Auditable:** Every dispatch is logged in GitHub Actions of both source and target repos.

### Negative / Trade-offs

- **`MEMORY_BOT_TOKEN` required:** `GITHUB_TOKEN` cannot dispatch to other repos. A PAT
  with `repo` scope across the org is needed. This is tracked as vault ref `MEMORY_BOT_TOKEN`.
- **Target repos need a receive workflow:** Repos without the receive workflow will silently
  receive the dispatch but do nothing with it (graceful degradation).
- **Rate limiting:** For very large orgs (500+ repos), dispatches may hit the GitHub API
  rate limit. The workflow uses sequential dispatch with built-in failure tolerance.

---

## Implementation Notes

- Template receive workflow: `.github/workflows/memory-receive-template.yml`
- Install in target repos by copying and enabling the template.
- For local machines: existing `install-hooks.sh --profile` mechanism is sufficient.
- Cloud sync (ADR-001 extension): `cloud-sync.sh` handles S3/GCS/Azure for environments
  where GitHub dispatch is not available.

---

## Related ADRs

- [ADR-001: Event-Based Append-Only Memory](001-event-based-memory.md)
- [ADR-002: PR-Based Memory Updates with Direct-Push Override](002-pr-vs-direct-push.md)
