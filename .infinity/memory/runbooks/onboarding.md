# Runbook: Agent Onboarding

> **Infinity X One Systems — Infinity Core Memory**
> Document type: Runbook | Version: 1.0.0 | Status: Active

---

## Purpose

Step-by-step guide for onboarding a new AI agent (or a new human operator) to the Infinity Core Memory system. This ensures every agent begins with a consistent, rehydrated context.

---

## For Human Operators — First-Time Setup

### Step 1: Clone the repository
```bash
git clone https://github.com/Infinity-X-One-Systems/infinity-core-memory.git
cd infinity-core-memory
```

### Step 2: Install dependencies
```bash
pip install -r scripts/requirements.txt
```

Or with Docker (no local Python needed):
```bash
docker compose -f .infinity/memory/docker-compose.yml build
```

### Step 3: Generate your first snapshot
```bash
bash scripts/memory_generate.sh
```

### Step 4: Review outputs
- `.infinity/ACTIVE_MEMORY.md` — Human-readable memory
- `.infinity/memory/snapshots/latest.json` — Machine-readable snapshot
- `.infinity/memory/snapshots/latest.md` — Markdown snapshot

### Step 5: Configure GitHub Actions secrets
In your repository settings, add:
- `MEMORY_BOT_TOKEN` — A Personal Access Token (PAT) with `repo` and `workflow` scopes (only if you want the workflow to open PRs as a bot identity). Otherwise, the default `GITHUB_TOKEN` is used.

### Step 6: Enable branch protection (recommended)
Protect `main` to require PR reviews. The memory workflow will open PRs rather than committing directly.

---

## For AI Agents — Session Start Rehydration

### Option A: GitHub Copilot (VS Code)
Copilot automatically reads `.github/copilot-instructions.md`. No action required.

### Option B: GitHub Copilot (Mobile/Web)
1. Open `.infinity/AGENT_ENTRYPOINT.md` in the repository.
2. Copy its content.
3. Paste it as the first message in your Copilot chat session.

### Option C: ChatGPT
1. Run the rehydration script:
   ```bash
   bash scripts/rehydrate.sh --print
   ```
   Or on Windows:
   ```powershell
   .\scripts\rehydrate.ps1 -Print
   ```
2. Copy the printed bundle.
3. Paste it at the start of a new ChatGPT conversation.

### Option D: Custom API Agent
```python
import json

with open(".infinity/memory/snapshots/latest.json") as f:
    snapshot = json.load(f)

# Include snapshot in agent system prompt or tool call
system_prompt = f"""
You are operating in the Infinity X One Systems ecosystem.
Current memory snapshot generated at: {snapshot['generated_at']}
Repository: {snapshot['repo']['owner']}/{snapshot['repo']['name']}
...
"""
```

---

## What Agents Must Know

After rehydration, every agent must:

1. **Apply TAP Protocol**: Policy > Authority > Truth for all decisions.
2. **Never output secrets**: Redaction is enforced but agents must self-enforce.
3. **Validate before writing events**: All new events must conform to `event.schema.json`.
4. **Append, never overwrite events**: Event files are append-only.
5. **Request regeneration after event writes**: Trigger `scripts/memory_generate.sh` or file a GitHub Actions dispatch after appending events.

---

## Adding Your First Event

```bash
# Get a new UUID
python -c "import uuid; print(uuid.uuid4())"

# Append an event
cat >> .infinity/memory/events/$(date +%Y-%m).ndjson << 'EOF'
{"id":"<your-uuid>","schema_version":"1.0.0","type":"agent.rehydration.completed","timestamp":"<ISO8601>","source":{"type":"local","ref":"onboarding"},"actor":{"type":"human","login":"<your-login>"},"data":{"note":"First onboarding event"},"tags":["onboarding"]}
EOF

# Regenerate snapshots
bash scripts/memory_generate.sh
```

---

## Offboarding (Revoking Agent Authority)

1. Record a `tap.authority.revoked` event in the events log.
2. Remove any secrets the agent had access to (rotate PATs, etc.).
3. Update `vault_refs` in the snapshot config if applicable.
4. Regenerate the snapshot.

---

## References

- Regeneration Runbook: [`regeneration.md`](./regeneration.md)
- Incident Recovery: [`incident-recovery.md`](./incident-recovery.md)
- Agent Entrypoint: [`../../AGENT_ENTRYPOINT.md`](../../AGENT_ENTRYPOINT.md)
- TAP Governance: [`../policies/tap-governance.md`](../policies/tap-governance.md)
