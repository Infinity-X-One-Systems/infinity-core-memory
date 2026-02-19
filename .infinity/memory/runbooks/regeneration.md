# Runbook: Memory Regeneration

> **Infinity X One Systems — Infinity Core Memory**
> Document type: Runbook | Version: 1.0.0 | Status: Active

---

## Purpose

Step-by-step instructions for regenerating the memory snapshot artifacts:
- `.infinity/ACTIVE_MEMORY.md`
- `.infinity/memory/snapshots/latest.json`
- `.infinity/memory/snapshots/latest.md`

---

## When to Run

| Situation | Method |
|-----------|--------|
| After adding new events to `.infinity/memory/events/` | Local or GitHub Actions |
| After modifying snapshot config | Local regeneration |
| After policy/schema changes | Local + verify output |
| Scheduled freshness check | GitHub Actions (automatic) |
| Incident recovery | See `incident-recovery.md` |

---

## Prerequisites

### Local (Python)
- Python 3.9+
- `pip install jsonschema` (or via requirements: `pip install -r scripts/requirements.txt`)

### Local (Docker)
- Docker Engine 20.10+
- Docker Compose v2+

### GitHub Actions
- Repository has `MEMORY_BOT_TOKEN` secret configured (or uses default `GITHUB_TOKEN`).

---

## Method 1: Local Python Script

```bash
# From repo root
bash scripts/memory_generate.sh
```

Or on Windows:
```powershell
# From repo root
.\scripts\memory_generate.ps1
```

### Dry-run (no files written)
```bash
bash scripts/memory_generate.sh --dry-run
```

### What it does
1. Validates all `.ndjson` files in `.infinity/memory/events/` against `event.schema.json`.
2. Applies redaction rules from `redaction-rules.json`.
3. Writes `latest.json` and `latest.md` to `.infinity/memory/snapshots/`.
4. Writes `ACTIVE_MEMORY.md` to `.infinity/`.

---

## Method 2: Docker Compose

```bash
# From repo root
docker compose -f .infinity/memory/docker-compose.yml up --build
```

This runs the snapshot builder in an isolated container and writes outputs to the host via volume mount.

### To print rehydration bundle only (no file writes)
```bash
docker compose -f .infinity/memory/docker-compose.yml run --rm memory-generator --print
```

---

## Method 3: GitHub Actions (Manual Trigger)

1. Navigate to **Actions** → **Memory Regeneration** in the GitHub UI.
2. Click **Run workflow**.
3. Select `main` branch.
4. Click **Run workflow**.

The workflow will:
1. Run the snapshot builder.
2. Open a Pull Request (or commit directly if configured) with updated artifacts.

---

## Verification Checklist

After regeneration, verify:

- [ ] `.infinity/ACTIVE_MEMORY.md` exists and contains a `Generated:` timestamp.
- [ ] `.infinity/memory/snapshots/latest.json` validates against `snapshot.schema.json`.
- [ ] `.infinity/memory/snapshots/latest.md` is human-readable.
- [ ] No `[REDACTED:*]` markers appear unexpectedly (they should only appear when masking real secrets).
- [ ] `events_digest.total_events` matches the number of event lines in all `.ndjson` files.

### Validation command
```bash
python scripts/snapshot_builder.py --validate-only
```

---

## Troubleshooting

| Problem | Cause | Fix |
|---------|-------|-----|
| `jsonschema` not installed | Missing dependency | `pip install jsonschema` |
| Schema validation fails | Malformed event in `.ndjson` | Open the flagged file, fix the JSON line |
| `ACTIVE_MEMORY.md` not updated | Script ran in `--dry-run` mode | Re-run without `--dry-run` |
| Docker fails with permission error | Volume mount permission | Run `chmod 777 .infinity/memory/snapshots/` or use `--user` flag |
| GitHub Actions PR not created | Token lacks `pull_requests: write` | Check workflow permissions or use PAT secret |

---

## References

- Incident Recovery Runbook: [`incident-recovery.md`](./incident-recovery.md)
- Onboarding Runbook: [`onboarding.md`](./onboarding.md)
- TAP Governance: [`../policies/tap-governance.md`](../policies/tap-governance.md)
