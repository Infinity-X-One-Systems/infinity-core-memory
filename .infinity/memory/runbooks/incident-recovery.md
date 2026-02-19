# Runbook: Incident Recovery

> **Infinity X One Systems — Infinity Core Memory**
> Document type: Runbook | Version: 1.0.0 | Status: Active

---

## Purpose

Recovery procedures for incidents affecting the Infinity Core Memory system, including corrupted snapshots, accidental secret exposure, and schema drift.

---

## Incident Classification

| Severity | Definition | Response Time |
|----------|------------|---------------|
| P0 — Critical | Secret leaked to repository | Immediate (< 15 min) |
| P1 — High | Snapshot corrupted / ACTIVE_MEMORY.md missing | < 1 hour |
| P2 — Medium | Schema validation failures blocking automation | < 4 hours |
| P3 — Low | Stale memory (> 24 hours) without trigger | < 24 hours |

---

## P0: Secret Leaked to Repository

### Symptoms
- `redacted_count` is 0 but a known secret pattern is visible in committed files.
- GitHub secret scanning alert fires.

### Response

1. **Revoke the secret immediately** at its source (GitHub, AWS console, OpenAI, etc.).
2. Remove the secret from git history using BFG or `git filter-repo`:
   ```bash
   # Using git-filter-repo (preferred)
   pip install git-filter-repo
   git filter-repo --path .infinity/memory/events/ --invert-paths  # nuclear option
   # OR target the specific file/string
   git filter-repo --replace-text <(echo 'YOUR_SECRET_VALUE==>>[REDACTED:manual]')
   ```
3. Force-push the cleaned history (requires admin override).
4. Rotate all secrets that were exposed.
5. File a `tap.policy.enforced` event documenting the incident.
6. Conduct a post-mortem within 48 hours.

### Prevention
- Enable GitHub secret scanning on the repository.
- Never write raw secrets to event files; use `vault_refs`.

---

## P1: Corrupted or Missing Snapshot

### Symptoms
- `.infinity/ACTIVE_MEMORY.md` is missing or shows `Generated: UNKNOWN`.
- `latest.json` fails schema validation.
- Agent reports it cannot load memory.

### Response

1. Check for recent failed GitHub Actions runs:
   ```
   gh run list --workflow=memory-update.yml --limit=5
   ```
2. Identify the last good commit:
   ```bash
   git log --oneline .infinity/memory/snapshots/latest.json | head -5
   ```
3. Restore from last good commit:
   ```bash
   git checkout <GOOD_COMMIT_SHA> -- .infinity/memory/snapshots/latest.json
   git checkout <GOOD_COMMIT_SHA> -- .infinity/ACTIVE_MEMORY.md
   ```
4. Re-run regeneration to produce a fresh snapshot:
   ```bash
   bash scripts/memory_generate.sh
   ```
5. Commit and push the restored artifacts.

---

## P2: Schema Validation Failures

### Symptoms
- `snapshot_builder.py` exits with non-zero code and `SchemaError` or `ValidationError`.
- GitHub Actions workflow fails on validation step.

### Response

1. Run validation in verbose mode:
   ```bash
   python scripts/snapshot_builder.py --validate-only --verbose
   ```
2. Identify which event file and line number contains the invalid event.
3. Fix the malformed JSON line in the event file.
4. If the schema itself changed (version bump), update existing events:
   - Bump `schema_version` fields in affected events.
   - Add migration notes to this runbook.
5. Re-run validation to confirm resolution.

---

## P3: Stale Memory

### Symptoms
- `ACTIVE_MEMORY.md` header shows `Generated:` timestamp older than expected SLA.
- Scheduled workflow has not run.

### Response

1. Check GitHub Actions schedule:
   ```
   gh run list --workflow=memory-update.yml
   ```
2. If the workflow is disabled or erroring, manually trigger:
   ```
   gh workflow run memory-update.yml
   ```
3. If automation is unavailable, regenerate locally and push:
   ```bash
   bash scripts/memory_generate.sh
   git add .infinity/
   git commit -m "chore: manual memory regeneration"
   git push
   ```

---

## Post-Incident Template

After any P0 or P1 incident, record a `tap.policy.enforced` event:

```json
{
  "id": "<new-uuid>",
  "schema_version": "1.0.0",
  "type": "tap.policy.enforced",
  "timestamp": "<ISO8601_UTC>",
  "source": { "type": "github", "ref": "Infinity-X-One-Systems/infinity-core-memory" },
  "actor": { "type": "human", "login": "<your-login>" },
  "data": {
    "action": "incident_recovery",
    "severity": "P0",
    "description": "<brief description>",
    "resolution": "<what was done>"
  },
  "tags": ["incident", "recovery"]
}
```

---

## References

- Regeneration Runbook: [`regeneration.md`](./regeneration.md)
- Redaction Policy: [`../policies/redaction.md`](../policies/redaction.md)
- TAP Governance: [`../policies/tap-governance.md`](../policies/tap-governance.md)
