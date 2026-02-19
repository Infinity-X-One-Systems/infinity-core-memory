# Copilot Runtime Parity Documentation

> **Infinity X One Systems — Infinity Core Memory**
> Document type: Policy | Version: 1.0.0 | Status: Active

---

## Purpose

This document captures the **capabilities, limitations, and formatting constraints** for AI agents (GitHub Copilot, ChatGPT, and others) interacting with this repository and the Infinity Core Memory system. It serves as the runtime parity guide so all agents behave consistently regardless of interface.

---

## Agents Covered

| Agent | Interface | Auto-load Memory? | Rehydration Method |
|-------|-----------|-------------------|--------------------|
| GitHub Copilot (VS Code) | Editor sidebar | ✅ Via `.github/copilot-instructions.md` (see below) | Automatic on repo open |
| GitHub Copilot (Mobile / Web) | Chat | ❌ Not automatic | Paste `ACTIVE_MEMORY.md` content |
| ChatGPT (web/API) | Chat | ❌ Not automatic | Paste rehydration bundle (see `scripts/rehydrate.sh --print`) |
| Custom agents (API) | Programmatic | Configurable | Load `latest.json` via API at session start |

---

## Key Constraint

> **We cannot force proprietary clients to automatically load memory on login.**
>
> Instead, the system ensures memory artifacts are always **fresh**, **discoverable**, and **easy to paste/import**.
>
> Best-effort UX:
> - GitHub Copilot (editor): Use `.github/copilot-instructions.md` to instruct it to load `.infinity/AGENT_ENTRYPOINT.md` at session start.
> - ChatGPT/mobile: Use the `--print` mode of `scripts/rehydrate.sh` or `scripts/rehydrate.ps1` to get a copy-paste bundle.

---

## GitHub Copilot — Capabilities & Limitations

### Capabilities (as of documented runtime)
- Reads and generates code in all major languages.
- Can reference files within the open repository via `@workspace` or file picker.
- Supports custom instructions via `.github/copilot-instructions.md`.
- Can execute terminal commands via Copilot Workspace agent mode.
- Can open PRs via Copilot Workspace.

### Limitations
- Cannot autonomously load external URLs at session start without user action.
- Cannot run scripts automatically on login.
- Mobile/web interface has no file system access — memory must be pasted manually.
- Context window size varies; large snapshots may need to be trimmed.
- Cannot store long-term memory between sessions natively (relies on this system).

### Formatting Constraints
- Prefer Markdown for structured output.
- Use fenced code blocks with language identifiers.
- Maximum recommended paste size for context: ~8,000 tokens (~32KB text).
- Use `ACTIVE_MEMORY.md` (compact) rather than `latest.json` (verbose) for pasting.

---

## ChatGPT — Capabilities & Limitations

### Capabilities
- Reads pasted Markdown and JSON.
- Supports custom GPT system prompts for persistent context (GPT Builder).
- Can use `ACTIVE_MEMORY.md` as a system prompt document in a custom GPT.

### Limitations
- No direct file system access.
- No GitHub API access without plugin/tool.
- Context window depends on model (GPT-4o: ~128k tokens).
- Memory does not persist between standard conversations; use custom GPTs or paste each time.

### Formatting Constraints
- Paste `ACTIVE_MEMORY.md` at the start of a new conversation.
- Use the rehydration bundle format (from `--print` mode) for compact context.
- Avoid pasting raw `latest.json` unless the agent explicitly requests structured data.

---

## Rehydration Bundle Format

The rehydration bundle is a compact Markdown document produced by `scripts/rehydrate.sh --print` (or `.ps1`). It contains:

1. A brief system identity block.
2. The TAP protocol summary.
3. Repository inventory.
4. Active services/domains/tunnels (no secrets).
5. The last 5 events from memory.
6. Instructions for the agent on what to do next.

**Bundle size target:** ≤ 4,000 tokens.

---

## `.github/copilot-instructions.md` Integration

This repository includes `.github/copilot-instructions.md` which instructs GitHub Copilot to:
1. Read `.infinity/AGENT_ENTRYPOINT.md` at the start of every session.
2. Apply TAP protocol to all decisions.
3. Never output raw secrets.
4. Always validate against schemas before generating events.

If the instructions file is missing, regenerate it using `scripts/memory_generate.sh`.

---

## Memory Freshness SLA

| Trigger | Max staleness |
|---------|--------------|
| Push to `main` | 5 minutes (GitHub Actions workflow) |
| PR merged | 5 minutes (GitHub Actions workflow) |
| Scheduled | 24 hours (daily cron) |
| Manual regeneration | Immediate |

---

## References

- Agent Entrypoint: [`../../AGENT_ENTRYPOINT.md`](../../AGENT_ENTRYPOINT.md)
- Active Memory: [`../../ACTIVE_MEMORY.md`](../../ACTIVE_MEMORY.md)
- TAP Governance: [`tap-governance.md`](./tap-governance.md)
- Redaction Policy: [`redaction.md`](./redaction.md)
