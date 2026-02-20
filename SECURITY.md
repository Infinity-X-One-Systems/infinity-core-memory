# Security Policy — Infinity Core Memory

## Supported Versions

| Version | Supported |
|---------|-----------|
| `main` branch | ✅ Active |

---

## Reporting a Vulnerability

**Do not open a public GitHub issue for security vulnerabilities.**

Please report security concerns directly to the repository owner via GitHub private vulnerability reporting:

1. Go to the [Security tab](https://github.com/Infinity-X-One-Systems/infinity-core-memory/security) of this repository.
2. Click **"Report a vulnerability"**.
3. Provide a clear description, reproduction steps, and impact assessment.

You will receive an acknowledgement within 48 hours and a resolution target within 7 days for critical issues.

---

## Security Principles (TAP-Governed)

All security decisions in this repository resolve under the **TAP Protocol**:

1. **Policy** — [`tap-governance.md`](.infinity/memory/policies/tap-governance.md) and [`redaction.md`](.infinity/memory/policies/redaction.md) are the highest authority.
2. **Authority** — Explicit security grants recorded as append-only events.
3. **Truth** — Observable facts: code, logs, CI results, contract validation output.

---

## Secret Handling Rules

**Zero secrets in code** is an absolute, non-negotiable constraint:

- No raw tokens, passwords, API keys, or private keys in source files, comments, logs, events, snapshots, or contract files.
- Use **GitHub Actions Secrets** for CI/CD credentials.
- Reference secrets by `vault_ref` name only; never output their values.
- Redaction is enforced at snapshot generation time by `scripts/snapshot_builder.py`.

### Forbidden Patterns (auto-scanned in CI)

The following regex patterns are blocked from appearing in contract files and snapshots:

| Pattern | Type |
|---------|------|
| `ghp_[A-Za-z0-9]{36}` | GitHub Personal Access Token |
| `ghs_[A-Za-z0-9]{36}` | GitHub App installation token |
| `github_pat_[A-Za-z0-9_]{82}` | Fine-grained PAT |
| `sk-[A-Za-z0-9]{32}` | OpenAI API key |
| `AKIA[0-9A-Z]{16}` | AWS Access Key ID |
| `-----BEGIN (RSA\|EC\|OPENSSH\|DSA )?PRIVATE KEY-----` | Private key material |

### Forbidden JSON Keys (auto-scanned in CI)

The following key names must never appear in contract or snapshot JSON:

`token`, `secret`, `password`, `api_key`, `private_key`, `access_token`, `refresh_token`, `client_secret`

---

## CI Security Controls

Every pull request and push to `contracts/` triggers the `validate-contract.yml` workflow which:

1. **Validates** `context.json` against `context.schema.json` (fail loud on schema errors).
2. **Scans** for forbidden patterns (regex) in the contract file.
3. **Scans** for forbidden keys in the contract JSON.
4. **Rejects** any change that fails these checks.

The `memory-update.yml` workflow additionally runs a secret-pattern grep across generated snapshot files before committing.

---

## Operator Context Contract Security

The `contracts/operator-context/v1/context.json` file:

- Contains **no credentials** — only public identifiers (GitHub logins, repo slugs, numeric IDs).
- Is validated against `context.schema.json` on every PR.
- Is versioned (immutable at each `v*/` path once merged to `main`).
- May be safely committed to the repository.

---

## Dependency Security

- GitHub Actions use pinned major versions (`actions/checkout@v4`, `actions/setup-python@v5`).
- Python dependencies are listed in `scripts/requirements.txt` and installed in isolated CI environments.
- No npm or other package managers are used in this repository.

---

## Branch Protection

- `main` is protected: all changes require a pull request with passing CI.
- Direct pushes to `main` are disabled by default (`MEMORY_DIRECT_PUSH` variable must be explicitly set to opt in, and only for snapshot automation).
