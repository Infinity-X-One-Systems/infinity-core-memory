# Security Policy

## Supported Versions

| Version | Supported |
|---------|-----------|
| `main` branch | ✅ Actively maintained |
| All other branches | ❌ Best-effort only |

---

## Reporting a Vulnerability

**Do not report security vulnerabilities via public GitHub Issues.**

Please report security vulnerabilities via one of these channels:

1. **GitHub Security Advisories (preferred):**
   Navigate to [Security → Advisories → New Draft Advisory](https://github.com/Infinity-X-One-Systems/infinity-core-memory/security/advisories/new)
   in this repository and submit a private report.

2. **Direct contact:**
   Email the Infinity X One Systems security team. Use the contact information
   from the organization's public profile.

---

## Response Timeline

| Stage | Target |
|-------|--------|
| Acknowledgement | Within 48 hours |
| Initial triage | Within 5 business days |
| Remediation plan | Within 10 business days |
| Fix + disclosure | Coordinated with reporter |

---

## Scope

### In Scope

- The snapshot builder (`scripts/snapshot_builder.py`) and all memory generation scripts.
- GitHub Actions workflows (`.github/workflows/`).
- Schema validation logic (`.infinity/memory/schemas/`).
- Secret redaction logic (`.infinity/memory/policies/redaction-rules.json`).
- Any mechanism that could cause secrets to leak into committed artifacts.

### Out of Scope

- Theoretical attacks with no practical impact.
- Issues in third-party dependencies (please report upstream).
- Social engineering.

---

## Security Posture

### No Secrets in Artifacts

This repository enforces zero-secret posture at multiple layers:

1. **Redaction at generation time:** `snapshot_builder.py` applies redaction rules from
   `.infinity/memory/policies/redaction-rules.json` before writing any output file.
2. **Secret scan in CI:** Every `memory-update.yml` run scans output artifacts for known
   secret patterns (GitHub tokens, AWS keys, Slack tokens, OpenAI keys, etc.).
3. **Health monitoring:** `memory-health.yml` scans committed artifacts every 4 hours.

### Vault References

Secrets are never stored in memory artifacts. Only vault reference *names* appear:

```
MEMORY_BOT_TOKEN → GitHub Actions Secrets
```

### Permissions

GitHub Actions workflows follow least-privilege:

| Workflow | Permissions |
|----------|-------------|
| `memory-update.yml` | `contents: write`, `pull-requests: write` |
| `memory-health.yml` | `contents: read`, `issues: write` |
| `memory-broadcast.yml` | `contents: read` |
| `memory-auto-merge.yml` | `pull-requests: write`, `contents: write` |
| `memory-test.yml` | `contents: read` |

### Branch Protection

The `main` branch requires:
- CI checks passing before merge.
- No direct pushes (all changes via PR, except memory bot with `MEMORY_DIRECT_PUSH=true`).

---

## Incident Response

If a secret is accidentally committed, follow the
[Incident Recovery Runbook](.infinity/memory/runbooks/incident-recovery.md) immediately.

Key steps:
1. Rotate the secret immediately.
2. Remove from git history (force push / BFG).
3. Revoke any tokens that may have been exposed.
4. Record a security incident event in the event log.
5. Notify affected parties per your organization's incident response plan.
