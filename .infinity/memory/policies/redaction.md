# Redaction Policy

> **Infinity X One Systems — Infinity Core Memory**
> Document type: Policy | Version: 1.0.0 | Status: Active

---

## Overview

All memory artifacts (events, snapshots, `ACTIVE_MEMORY.md`) **must be free of secrets** before being committed to the repository or printed as rehydration bundles. This policy defines what constitutes a secret, the redaction rules, and the enforcement mechanism.

---

## What Counts as a Secret

The following are **always redacted**:

| Category | Examples |
|----------|---------|
| API keys / tokens | `ghp_*`, `sk-*`, `xoxb-*`, `AKIA*`, bearer tokens |
| Passwords | Any value after `password=`, `passwd=`, `pwd=` |
| Private keys | PEM blocks (`-----BEGIN * KEY-----`) |
| Connection strings | `postgres://user:pass@host`, `mongodb+srv://...` with credentials |
| Webhook secrets | HMAC signing secrets |
| OAuth credentials | `client_secret`, `refresh_token` |
| SSH keys | OpenSSH private key blocks |
| JWT tokens | Three-segment base64url strings matching JWT pattern |
| Cloud credentials | AWS access keys, GCP service account JSON, Azure SAS tokens |
| `.env` values | Any `KEY=value` pair from dotenv files |

---

## Redaction Rules Configuration

Redaction rules are defined as a JSON file consumed by the snapshot builder.

**Default rules file:** `.infinity/memory/policies/redaction-rules.json`

Each rule entry:
```json
{
  "name": "Human-readable name",
  "pattern": "<regex>",
  "replacement": "[REDACTED:<name>]",
  "severity": "critical|high|medium"
}
```

The snapshot builder applies rules to **all string values** in the event `data` payload recursively, and to `actor.login` if it matches an internal-only pattern.

---

## Redaction Rules (Default Set)

See [`redaction-rules.json`](./redaction-rules.json) for the machine-readable version.

| Name | Pattern (simplified) | Replacement |
|------|-----------------------|-------------|
| `github_pat` | `ghp_[A-Za-z0-9]{36}` | `[REDACTED:github_pat]` |
| `github_token_ghs` | `ghs_[A-Za-z0-9]{36}` | `[REDACTED:github_token_ghs]` |
| `github_token_gho` | `gho_[A-Za-z0-9]{36}` | `[REDACTED:github_token_gho]` |
| `openai_key` | `sk-[A-Za-z0-9]{32,}` | `[REDACTED:openai_key]` |
| `aws_access_key` | `AKIA[0-9A-Z]{16}` | `[REDACTED:aws_access_key]` |
| `pem_block` | `-----BEGIN [A-Z ]+-----` (multiline) | `[REDACTED:pem_block]` |
| `password_kv` | `(?i)(password\|passwd\|pwd)\s*[=:]\s*\S+` | `[REDACTED:password_kv]` |
| `connection_string` | URLs containing `://user:pass@` | `[REDACTED:connection_string]` |
| `jwt_token` | Three-segment base64url | `[REDACTED:jwt_token]` |
| `slack_token` | `xoxb-[0-9A-Za-z-]+` | `[REDACTED:slack_token]` |

---

## Enforcement

1. **Pre-commit hook** (optional, local): Runs redaction scan before `git commit`.
2. **Snapshot builder** (`scripts/snapshot_builder.py`): Always applies redaction before writing any output file.
3. **GitHub Actions**: Workflow verifies no `[REDACTED:*]` markers are present in committed files (they should never reach commit stage).

If the snapshot builder detects a redaction, it:
- Replaces the value in the output.
- Sets `redacted: true` on the event.
- Increments `events_digest.redacted_count` in the snapshot.
- Logs a warning to stderr.

---

## Operator Responsibilities

- **Never** place raw secrets in `.infinity/memory/events/*.ndjson` files.
- Use `vault_refs` in the snapshot to reference secrets by name only.
- Run `scripts/memory_generate.sh --dry-run` locally to verify output before pushing.

---

## Audit

Redaction events are recorded implicitly via the `redacted: true` flag on events and the `redacted_count` in snapshot digests. For forensic purposes, operators should review event files before committing.

---

## References

- TAP Governance: [`tap-governance.md`](./tap-governance.md)
- Snapshot Builder: [`../../scripts/snapshot_builder.py`](../../scripts/snapshot_builder.py)
