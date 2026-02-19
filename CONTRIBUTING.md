# Contributing to Infinity Core Memory

> **TAP Protocol is the law.** All contributions must resolve through: Policy > Authority > Truth.

Thank you for contributing to the Infinity Core Memory system — the enterprise-grade, event-sourced memory backbone for Infinity X One Systems AI agents.

---

## Table of Contents

1. [Code of Conduct](#code-of-conduct)
2. [Getting Started](#getting-started)
3. [Development Workflow](#development-workflow)
4. [Contribution Types](#contribution-types)
5. [Code Quality Gates](#code-quality-gates)
6. [Testing](#testing)
7. [Pull Request Process](#pull-request-process)
8. [Security](#security)

---

## Code of Conduct

This project adheres to the [Contributor Covenant Code of Conduct](CODE_OF_CONDUCT.md).
By participating, you are expected to uphold this standard.

---

## Getting Started

### Prerequisites

- Python 3.12+
- Bash 4+ (Linux/macOS) or PowerShell 5.1+ (Windows)
- Git 2.30+
- pip (Python package manager)

### Local Setup

```bash
# 1. Clone the repository
git clone https://github.com/Infinity-X-One-Systems/infinity-core-memory.git
cd infinity-core-memory

# 2. Install Python dependencies
pip install -r scripts/requirements.txt

# 3. Install git hooks and shell profile
bash scripts/install-hooks.sh --profile

# 4. Validate the memory system
bash scripts/memory_generate.sh --validate-only --verbose

# 5. Generate a fresh snapshot
bash scripts/memory_generate.sh --verbose
```

---

## Development Workflow

1. **Create a branch** from `main`:
   ```bash
   git checkout -b feat/your-feature-name
   ```

2. **Make changes** following the [Code Quality Gates](#code-quality-gates).

3. **Run the test suite** before pushing:
   ```bash
   bash scripts/test_memory_system.sh
   ```

4. **Validate events** if you've added any:
   ```bash
   bash scripts/memory_generate.sh --validate-only --verbose
   ```

5. **Regenerate snapshots** after any memory system changes:
   ```bash
   bash scripts/memory_generate.sh --verbose
   ```

6. **Open a PR** against `main` — never commit directly to `main`.

---

## Contribution Types

### Adding Events

Events are the single source of truth. Append to `.infinity/memory/events/YYYY-MM.ndjson`:

```bash
UUID=$(python3 -c "import uuid; print(uuid.uuid4())")
cat >> .infinity/memory/events/$(date +%Y-%m).ndjson << EOF
{"id":"${UUID}","schema_version":"1.0.0","type":"agent.decision.recorded","timestamp":"$(date -u +%Y-%m-%dT%H:%M:%SZ)","source":{"type":"agent","ref":"github-copilot"},"actor":{"type":"agent","login":null,"display_name":"Overseer-Prime"},"data":{"decision":"<decision>","rationale":"<rationale>","alternatives_considered":[],"impact":"local","follow_up_issues":[]},"tags":["decision"],"redacted":false}
EOF
bash scripts/memory_generate.sh
```

> **Never** edit or delete existing event lines — events are append-only.

### Modifying Policies

Policy changes must include:
1. A pull request with description explaining the governance rationale.
2. An updated ADR in `.infinity/memory/adr/` if the change is architectural.
3. A `tap.policy.enforced` event recorded after the change.

### Adding Runbooks

Place new runbooks in `.infinity/memory/runbooks/` following the existing format.
Reference the runbook in the relevant section of `ACTIVE_MEMORY.md` via snapshot config.

### Modifying Scripts

- **Python** (`snapshot_builder.py`): type hints required, docstrings on all public functions, `ruff`/`black` formatting.
- **Bash**: `set -euo pipefail` always, shellcheck-clean, no unquoted variables.
- **PowerShell**: `Set-StrictMode -Version Latest` always.

---

## Code Quality Gates

All contributions MUST pass all five gates before merging:

| Gate | Requirement |
|------|-------------|
| ✅ Zero Failure | Code is defensive, self-healing, idempotent, and tested |
| ✅ Zero Tech Debt | Documented; no TODO without a linked GitHub issue |
| ✅ Governance First | TAP applied; no secrets in code or events |
| ✅ Scale-Ready | Stateless where possible; no hardcoded limits |
| ✅ Observable | Structured logs and error paths on all critical code |

**Absolute rules:**
- No raw secrets in code, comments, logs, or events — use vault_ref names only.
- Every `TODO` must reference `#issue-number`.
- No direct commits to `main` — always PR + CI-passing.
- Schema-validate all JSON inputs and outputs.
- No silent failures — explicit error handling everywhere.

---

## Testing

Run the full test suite:

```bash
bash scripts/test_memory_system.sh
```

This validates:
1. Schema validation of all events
2. Snapshot generation (dry-run)
3. Secret scan of all artifacts
4. Event count drift detection
5. Snapshot freshness (relative check)

GitHub Actions will also run these checks automatically on every PR via the `memory-test.yml` workflow.

---

## Pull Request Process

1. Ensure your branch is up to date with `main`.
2. Ensure all CI checks pass (`memory-test.yml`).
3. Fill out the PR template completely.
4. Request review from a code owner (see `CODEOWNERS`).
5. Memory snapshot PRs labeled `memory` are auto-approved and auto-squash-merged.
6. All other PRs require at least one human approval before merge.

---

## Security

**Security vulnerabilities must never be disclosed in public issues.**

See [SECURITY.md](SECURITY.md) for the full security policy and responsible disclosure process.

- No secrets belong in this repository — ever.
- If you accidentally commit a secret, follow the [Incident Recovery Runbook](.infinity/memory/runbooks/incident-recovery.md) immediately.
- All memory artifacts are scanned for secret patterns on every CI run.
