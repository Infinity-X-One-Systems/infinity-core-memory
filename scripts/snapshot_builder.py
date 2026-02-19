#!/usr/bin/env python3
"""
Infinity Core Memory — Snapshot Builder
========================================
Reads all NDJSON event files from .infinity/memory/events/,
validates against event.schema.json, applies redaction rules,
and produces deterministic outputs:
  - .infinity/memory/snapshots/latest.json
  - .infinity/memory/snapshots/latest.md
  - .infinity/ACTIVE_MEMORY.md

Usage:
  python scripts/snapshot_builder.py [--dry-run] [--print] [--validate-only] [--verbose]

Flags:
  --dry-run       Run all steps but do not write any output files.
  --print         Print the rehydration bundle to stdout (implies --dry-run for files).
  --validate-only Only validate events; exit 0 if valid, 1 if invalid.
  --verbose       Verbose logging.
"""

import argparse
import json
import os
import re
import sys
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

# ---------------------------------------------------------------------------
# Path resolution — works regardless of cwd
# ---------------------------------------------------------------------------
REPO_ROOT = Path(__file__).resolve().parent.parent
EVENTS_DIR = REPO_ROOT / ".infinity" / "memory" / "events"
SNAPSHOTS_DIR = REPO_ROOT / ".infinity" / "memory" / "snapshots"
SCHEMAS_DIR = REPO_ROOT / ".infinity" / "memory" / "schemas"
POLICIES_DIR = REPO_ROOT / ".infinity" / "memory" / "policies"
ACTIVE_MEMORY_PATH = REPO_ROOT / ".infinity" / "ACTIVE_MEMORY.md"

EVENT_SCHEMA_PATH = SCHEMAS_DIR / "event.schema.json"
SNAPSHOT_SCHEMA_PATH = SCHEMAS_DIR / "snapshot.schema.json"
REDACTION_RULES_PATH = POLICIES_DIR / "redaction-rules.json"

SNAPSHOT_CONFIG_PATH = REPO_ROOT / ".infinity" / "memory" / "snapshot-config.json"
ADR_DIR = REPO_ROOT / ".infinity" / "memory" / "adr"

LAST_EVENTS_COUNT = 10  # number of recent events to include in snapshot

# ---------------------------------------------------------------------------
# Optional jsonschema import
# ---------------------------------------------------------------------------
try:
    import jsonschema
    HAS_JSONSCHEMA = True
except ImportError:
    HAS_JSONSCHEMA = False


def log(msg: str, verbose: bool = False, is_verbose: bool = False) -> None:
    if is_verbose and not verbose:
        return
    prefix = "[snapshot_builder]"
    print(f"{prefix} {msg}", file=sys.stderr)


# ---------------------------------------------------------------------------
# Redaction
# ---------------------------------------------------------------------------

def load_redaction_rules() -> list[dict]:
    if not REDACTION_RULES_PATH.exists():
        return []
    with open(REDACTION_RULES_PATH) as f:
        return json.load(f)


def redact_string(value: str, rules: list[dict]) -> tuple[str, bool]:
    """Apply redaction rules to a string. Returns (redacted_value, was_redacted)."""
    changed = False
    for rule in rules:
        pattern = rule["pattern"]
        replacement = rule["replacement"]
        try:
            new_value, count = re.subn(pattern, replacement, value, flags=re.DOTALL)
            if count > 0:
                value = new_value
                changed = True
        except re.error:
            continue
    return value, changed


def redact_object(obj: Any, rules: list[dict]) -> tuple[Any, bool]:
    """Recursively redact all string values in a JSON-compatible object."""
    was_redacted = False
    if isinstance(obj, str):
        new_val, changed = redact_string(obj, rules)
        return new_val, changed
    elif isinstance(obj, dict):
        result = {}
        for k, v in obj.items():
            new_v, changed = redact_object(v, rules)
            result[k] = new_v
            if changed:
                was_redacted = True
        return result, was_redacted
    elif isinstance(obj, list):
        result = []
        for item in obj:
            new_item, changed = redact_object(item, rules)
            result.append(new_item)
            if changed:
                was_redacted = True
        return result, was_redacted
    else:
        return obj, False


# ---------------------------------------------------------------------------
# Event loading & validation
# ---------------------------------------------------------------------------

def load_events(verbose: bool = False) -> list[dict]:
    """Load and parse all NDJSON event files, sorted by filename."""
    events = []
    if not EVENTS_DIR.exists():
        return events

    ndjson_files = sorted(EVENTS_DIR.glob("*.ndjson"))
    for path in ndjson_files:
        log(f"Loading {path.name}", verbose=verbose, is_verbose=True)
        with open(path, encoding="utf-8") as f:
            for lineno, line in enumerate(f, start=1):
                line = line.strip()
                if not line:
                    continue
                try:
                    event = json.loads(line)
                    event["_source_file"] = path.name
                    event["_source_line"] = lineno
                    events.append(event)
                except json.JSONDecodeError as e:
                    log(f"ERROR: {path.name}:{lineno}: Invalid JSON: {e}")
                    sys.exit(1)
    return events


def validate_event(event: dict, schema: dict, verbose: bool = False) -> bool:
    """Validate a single event against the JSON schema. Returns True if valid."""
    if not HAS_JSONSCHEMA:
        log("WARNING: jsonschema not installed; skipping schema validation.", verbose=verbose)
        return True
    # Remove internal tracking fields before validation
    clean = {k: v for k, v in event.items() if not k.startswith("_")}
    try:
        jsonschema.validate(instance=clean, schema=schema)
        return True
    except jsonschema.ValidationError as e:
        src = event.get("_source_file", "unknown")
        line = event.get("_source_line", "?")
        log(f"ERROR: Validation failed in {src}:{line}: {e.message}")
        return False


def validate_all_events(events: list[dict], schema: dict, verbose: bool = False) -> bool:
    """Validate all events. Returns True if all pass."""
    all_valid = True
    for event in events:
        if not validate_event(event, schema, verbose=verbose):
            all_valid = False
    return all_valid


# ---------------------------------------------------------------------------
# Snapshot config
# ---------------------------------------------------------------------------

DEFAULT_CONFIG = {
    "repo": {
        "owner": "Infinity-X-One-Systems",
        "name": "infinity-core-memory",
        "default_branch": "main",
        "url": "https://github.com/Infinity-X-One-Systems/infinity-core-memory"
    },
    "summary": {
        "description": "Enterprise-grade persistent memory and rehydration system for AI agents.",
        "status": "active",
        "owner_team": "Infinity X One Systems",
        "last_human_update": None
    },
    "domains": [],
    "tunnels": [],
    "services": [],
    "vault_refs": [],
    "repository_inventory": [
        {
            "name": "infinity-core-memory",
            "owner": "Infinity-X-One-Systems",
            "url": "https://github.com/Infinity-X-One-Systems/infinity-core-memory",
            "purpose": "Persistent memory and rehydration system for AI agents.",
            "status": "active",
            "default_branch": "main",
            "notes": None
        }
    ],
    "tech_stack": [],
    "architecture": {},
    "cloud_sync": {},
    "known_issues": [],
    "next_actions": [],
    "team": {}
}

PROTOCOLS = {
    "tap": {
        "version": "1.0.0",
        "order": ["Policy", "Authority", "Truth"],
        "description": (
            "TAP Protocol: All decisions resolve as Policy > Authority > Truth. "
            "See .infinity/memory/policies/tap-governance.md."
        )
    },
    "design_standard": {
        "name": "110% Protocol",
        "principles": [
            "Zero Failure: Defensive, self-healing, strict, idempotent code.",
            "Zero Tech Debt: Documentation, logging, and scalability hooks.",
            "Governance First: TAP Protocol is the law."
        ]
    }
}


def load_snapshot_config() -> dict:
    if SNAPSHOT_CONFIG_PATH.exists():
        with open(SNAPSHOT_CONFIG_PATH, encoding="utf-8") as f:
            user_config = json.load(f)
        config = {**DEFAULT_CONFIG, **user_config}
        return config
    return DEFAULT_CONFIG


def load_adr_list() -> list[dict]:
    """Load Architecture Decision Records index from the ADR directory."""
    adrs = []
    if not ADR_DIR.exists():
        return adrs
    for path in sorted(ADR_DIR.glob("*.md")):
        if path.name == "000-template.md":
            continue
        # Parse the first two lines to get number and title
        try:
            with open(path, encoding="utf-8") as f:
                first_line = f.readline().strip()
            # Extract title from "# ADR-NNN: Title" format
            title = first_line.lstrip("#").strip()
            adrs.append({"file": path.name, "title": title})
        except OSError:
            continue
    return adrs


# ---------------------------------------------------------------------------
# Snapshot builder
# ---------------------------------------------------------------------------

def build_snapshot(events: list[dict], redaction_rules: list[dict], verbose: bool = False) -> dict:
    """Build the snapshot dict from events and config."""
    config = load_snapshot_config()
    now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")

    # Redact and count
    clean_events = []
    redacted_count = 0
    counts_by_type: dict[str, int] = {}
    last_ts = None

    for event in events:
        clean = {k: v for k, v in event.items() if not k.startswith("_")}
        clean, was_redacted = redact_object(clean, redaction_rules)
        if was_redacted:
            clean["redacted"] = True
            redacted_count += 1
            log(f"Redacted event id={clean.get('id', '?')}", verbose=verbose)

        event_type = clean.get("type", "unknown")
        counts_by_type[event_type] = counts_by_type.get(event_type, 0) + 1

        ts = clean.get("timestamp")
        if ts and (last_ts is None or ts > last_ts):
            last_ts = ts

        clean_events.append(clean)

    last_events = clean_events[-LAST_EVENTS_COUNT:]

    snapshot = {
        "schema_version": "1.0.0",
        "generated_at": now,
        "repo": config["repo"],
        "summary": config["summary"],
        "domains": config.get("domains", []),
        "tunnels": config.get("tunnels", []),
        "services": config.get("services", []),
        "vault_refs": config.get("vault_refs", []),
        "protocols": PROTOCOLS,
        "repository_inventory": config.get("repository_inventory", []),
        "tech_stack": config.get("tech_stack", []),
        "architecture": config.get("architecture", {}),
        "known_issues": config.get("known_issues", []),
        "next_actions": config.get("next_actions", []),
        "adrs": load_adr_list(),
        "events_digest": {
            "total_events": len(clean_events),
            "event_files": len(list(EVENTS_DIR.glob("*.ndjson"))) if EVENTS_DIR.exists() else 0,
            "last_event_timestamp": last_ts,
            "counts_by_type": counts_by_type,
            "redacted_count": redacted_count
        },
        "last_events": last_events
    }
    return snapshot


# ---------------------------------------------------------------------------
# Output generators
# ---------------------------------------------------------------------------

def snapshot_to_markdown(snapshot: dict) -> str:
    """Convert snapshot dict to a human-readable Markdown document."""
    lines = []
    repo = snapshot["repo"]
    summary = snapshot["summary"]
    digest = snapshot["events_digest"]
    gen_at = snapshot["generated_at"]
    protocols = snapshot["protocols"]

    lines.append(f"# Infinity Core Memory Snapshot")
    lines.append(f"")
    lines.append(f"**Generated:** {gen_at}  ")
    lines.append(f"**Repository:** [{repo['owner']}/{repo['name']}]({repo['url']})  ")
    lines.append(f"**Branch:** `{repo['default_branch']}`  ")
    lines.append(f"**Status:** {summary['status']}  ")
    lines.append(f"")
    lines.append(f"## Summary")
    lines.append(f"")
    lines.append(f"{summary['description']}")
    lines.append(f"")
    if summary.get("owner_team"):
        lines.append(f"**Owner:** {summary['owner_team']}  ")
    lines.append(f"")

    # TAP Protocol
    tap = protocols["tap"]
    ds = protocols["design_standard"]
    lines.append(f"## Protocols")
    lines.append(f"")
    lines.append(f"### TAP Protocol v{tap['version']}")
    lines.append(f"")
    lines.append(f"Resolution order: **{' > '.join(tap['order'])}**")
    lines.append(f"")
    lines.append(f"> {tap['description']}")
    lines.append(f"")
    lines.append(f"### {ds['name']}")
    lines.append(f"")
    for principle in ds["principles"]:
        lines.append(f"- {principle}")
    lines.append(f"")

    # Repository inventory
    if snapshot.get("repository_inventory"):
        lines.append(f"## Repository Inventory")
        lines.append(f"")
        lines.append(f"| Repository | Owner | Purpose | Status |")
        lines.append(f"|------------|-------|---------|--------|")
        for r in snapshot["repository_inventory"]:
            url = r.get("url") or ""
            name_link = f"[{r['name']}]({url})" if url else r["name"]
            lines.append(f"| {name_link} | {r['owner']} | {r['purpose']} | {r['status']} |")
        lines.append(f"")

    # Domains
    if snapshot.get("domains"):
        lines.append(f"## Domains")
        lines.append(f"")
        lines.append(f"| Domain | Status | Provider |")
        lines.append(f"|--------|--------|----------|")
        for d in snapshot["domains"]:
            lines.append(f"| {d['name']} | {d['status']} | {d.get('provider', '—')} |")
        lines.append(f"")

    # Tunnels
    if snapshot.get("tunnels"):
        lines.append(f"## Tunnels")
        lines.append(f"")
        lines.append(f"| Name | Type | Status | Public URL |")
        lines.append(f"|------|------|--------|------------|")
        for t in snapshot["tunnels"]:
            lines.append(f"| {t['name']} | {t['type']} | {t['status']} | {t.get('public_url', '—')} |")
        lines.append(f"")

    # Services
    if snapshot.get("services"):
        lines.append(f"## Services")
        lines.append(f"")
        lines.append(f"| Name | Type | Status | Endpoint |")
        lines.append(f"|------|------|--------|----------|")
        for s in snapshot["services"]:
            lines.append(f"| {s['name']} | {s['type']} | {s['status']} | {s.get('endpoint', '—')} |")
        lines.append(f"")

    # Vault refs
    if snapshot.get("vault_refs"):
        lines.append(f"## Vault References (no secrets)")
        lines.append(f"")
        lines.append(f"| Name | Vault | Description |")
        lines.append(f"|------|-------|-------------|")
        for v in snapshot["vault_refs"]:
            lines.append(f"| {v['name']} | {v['vault']} | {v['description']} |")
        lines.append(f"")

    # Events digest
    lines.append(f"## Events Digest")
    lines.append(f"")
    lines.append(f"| Metric | Value |")
    lines.append(f"|--------|-------|")
    lines.append(f"| Total events | {digest['total_events']} |")
    lines.append(f"| Event files | {digest['event_files']} |")
    lines.append(f"| Last event | {digest.get('last_event_timestamp', '—')} |")
    lines.append(f"| Redacted | {digest.get('redacted_count', 0)} |")
    lines.append(f"")
    if digest.get("counts_by_type"):
        lines.append(f"**Events by type:**")
        lines.append(f"")
        for etype, count in sorted(digest["counts_by_type"].items()):
            lines.append(f"- `{etype}`: {count}")
        lines.append(f"")

    # Last events
    if snapshot.get("last_events"):
        lines.append(f"## Recent Events (last {len(snapshot['last_events'])})")
        lines.append(f"")
        for ev in snapshot["last_events"]:
            ts = ev.get("timestamp", "?")
            etype = ev.get("type", "?")
            actor = ev.get("actor", {})
            actor_display = actor.get("display_name") or actor.get("login") or actor.get("type", "?")
            note = ev.get("data", {}).get("note", "")
            redacted_flag = " ⚠️ redacted" if ev.get("redacted") else ""
            lines.append(f"- `{ts}` **{etype}** by {actor_display}{redacted_flag}")
            if note:
                lines.append(f"  > {note}")
        lines.append(f"")

    return "\n".join(lines)


def build_active_memory(snapshot: dict) -> str:
    """Build the compact ACTIVE_MEMORY.md for agent rehydration."""
    repo = snapshot["repo"]
    summary = snapshot["summary"]
    digest = snapshot["events_digest"]
    tap = snapshot["protocols"]["tap"]
    ds = snapshot["protocols"]["design_standard"]
    gen_at = snapshot["generated_at"]

    lines = []
    lines.append(f"<!-- GENERATED BY snapshot_builder.py — DO NOT EDIT MANUALLY -->")
    lines.append(f"<!-- Regenerate with: bash scripts/memory_generate.sh -->")
    lines.append(f"")
    lines.append(f"# 🧠 Infinity Core Memory — Active Memory")
    lines.append(f"")
    lines.append(f"**Generated:** {gen_at}  ")
    lines.append(f"**Repository:** `{repo['owner']}/{repo['name']}`  ")
    lines.append(f"**Branch:** `{repo['default_branch']}`  ")
    lines.append(f"**Status:** `{summary['status']}`  ")
    lines.append(f"")
    lines.append(f"---")
    lines.append(f"")
    lines.append(f"## 🎯 Identity")
    lines.append(f"")
    lines.append(f"You are **Overseer-Prime**, the Autonomous Sovereign Intelligence of **Infinity X One Systems**.")
    lines.append(f"")
    lines.append(f"> {summary['description']}")
    lines.append(f"")
    if summary.get("owner_team"):
        lines.append(f"**Owner:** {summary['owner_team']}  ")
    lines.append(f"")
    lines.append(f"---")
    lines.append(f"")
    lines.append(f"## ⚖️ TAP Protocol v{tap['version']} (THE LAW)")
    lines.append(f"")
    lines.append(f"**Resolution order: {' > '.join(tap['order'])}**")
    lines.append(f"")
    for i, layer in enumerate(tap["order"], 1):
        lines.append(f"{i}. **{layer}** — {'Documented policies in `.infinity/memory/policies/`' if i==1 else 'Explicit grants from verified operators' if i==2 else 'Verifiable, observable facts: code, logs, snapshots'}")
    lines.append(f"")
    lines.append(f"---")
    lines.append(f"")
    lines.append(f"## 🔑 Design Standard: {ds['name']}")
    lines.append(f"")
    for principle in ds["principles"]:
        lines.append(f"- {principle}")
    lines.append(f"- Scale-Ready: Stateless where possible. Horizontally scalable.")
    lines.append(f"- Observable: Structured logs, metrics, and alerting on every critical path.")
    lines.append(f"")
    lines.append(f"---")
    lines.append(f"")
    lines.append(f"## 📦 Repository Inventory")
    lines.append(f"")
    for r in snapshot.get("repository_inventory", []):
        url = r.get("url") or ""
        link = f"[{r['owner']}/{r['name']}]({url})" if url else f"{r['owner']}/{r['name']}"
        notes = f" — _{r['notes']}_" if r.get("notes") else ""
        lines.append(f"- {link} — {r['purpose']} (`{r['status']}`){notes}")
    lines.append(f"")
    lines.append(f"---")
    lines.append(f"")

    # Architecture
    arch = snapshot.get("architecture", {})
    if arch:
        lines.append(f"## 🏗️ Architecture")
        lines.append(f"")
        if arch.get("pattern"):
            lines.append(f"**Pattern:** {arch['pattern']}")
            lines.append(f"")
        if arch.get("description"):
            lines.append(f"{arch['description']}")
            lines.append(f"")
        if arch.get("data_flow"):
            lines.append(f"**Data Flow:**")
            for step in arch["data_flow"]:
                lines.append(f"  {step}")
            lines.append(f"")
        if arch.get("key_decisions"):
            lines.append(f"**Key Decisions:**")
            for dec in arch["key_decisions"]:
                lines.append(f"- {dec}")
            lines.append(f"")
        lines.append(f"---")
        lines.append(f"")

    # Tech Stack
    if snapshot.get("tech_stack"):
        lines.append(f"## 🛠️ Technology Stack")
        lines.append(f"")
        lines.append(f"| Technology | Version | Role |")
        lines.append(f"|------------|---------|------|")
        for t in snapshot["tech_stack"]:
            lines.append(f"| **{t['name']}** | {t.get('version', '—')} | {t['role']} |")
        lines.append(f"")
        lines.append(f"---")
        lines.append(f"")

    # ADRs
    if snapshot.get("adrs"):
        lines.append(f"## 📜 Architecture Decisions (ADRs)")
        lines.append(f"")
        for adr in snapshot["adrs"]:
            lines.append(f"- `.infinity/memory/adr/{adr['file']}` — {adr['title']}")
        lines.append(f"")
        lines.append(f"---")
        lines.append(f"")

    # Domains/Tunnels/Services — only if populated
    if snapshot.get("domains"):
        lines.append(f"## 🌐 Domains")
        lines.append(f"")
        for d in snapshot["domains"]:
            lines.append(f"- `{d['name']}` ({d['status']})")
        lines.append(f"")
        lines.append(f"---")
        lines.append(f"")

    if snapshot.get("tunnels"):
        lines.append(f"## 🚇 Tunnels")
        lines.append(f"")
        for t in snapshot["tunnels"]:
            url_part = f" → {t['public_url']}" if t.get("public_url") else ""
            lines.append(f"- `{t['name']}` ({t['type']}, {t['status']}){url_part}")
        lines.append(f"")
        lines.append(f"---")
        lines.append(f"")

    if snapshot.get("services"):
        lines.append(f"## ⚙️ Services")
        lines.append(f"")
        for s in snapshot["services"]:
            ep = f" @ {s['endpoint']}" if s.get("endpoint") else ""
            lines.append(f"- `{s['name']}` ({s['type']}, {s['status']}){ep}")
        lines.append(f"")
        lines.append(f"---")
        lines.append(f"")

    if snapshot.get("vault_refs"):
        lines.append(f"## 🔐 Vault References (names only, no secrets)")
        lines.append(f"")
        for v in snapshot["vault_refs"]:
            lines.append(f"- `{v['name']}` in **{v['vault']}** — {v['description']}")
        lines.append(f"")
        lines.append(f"---")
        lines.append(f"")

    # Known Issues
    if snapshot.get("known_issues"):
        lines.append(f"## ⚠️ Known Issues")
        lines.append(f"")
        for issue in snapshot["known_issues"]:
            severity_icon = {"critical": "🔴", "high": "🟠", "medium": "🟡", "low": "🔵"}.get(
                issue.get("severity", "low"), "⚪"
            )
            lines.append(f"- {severity_icon} **{issue['id']}** — {issue['title']} ({issue.get('status', 'open')})")
            if issue.get("workaround"):
                lines.append(f"  - Workaround: {issue['workaround']}")
        lines.append(f"")
        lines.append(f"---")
        lines.append(f"")

    # Next Actions
    if snapshot.get("next_actions"):
        lines.append(f"## 🚀 Next Actions")
        lines.append(f"")
        for action in snapshot["next_actions"]:
            priority_icon = {"high": "🔴", "medium": "🟡", "low": "🔵"}.get(action.get("priority", "medium"), "⚪")
            assignee = f" (@{action['assignee']})" if action.get("assignee") else ""
            lines.append(f"- {priority_icon} **{action['id']}** — {action['title']}{assignee}")
        lines.append(f"")
        lines.append(f"---")
        lines.append(f"")

    lines.append(f"## 📊 Memory Digest")
    lines.append(f"")
    lines.append(f"- Total events: **{digest['total_events']}**")
    lines.append(f"- Last event: `{digest.get('last_event_timestamp', '—')}`")
    lines.append(f"- Redacted: {digest.get('redacted_count', 0)}")
    if digest.get("counts_by_type"):
        lines.append(f"- Event types: {', '.join(f'`{k}` ({v})' for k, v in sorted(digest['counts_by_type'].items()))}")
    lines.append(f"")
    lines.append(f"---")
    lines.append(f"")
    lines.append(f"## 📋 Recent Events")
    lines.append(f"")
    for ev in snapshot.get("last_events", [])[-5:]:
        ts = ev.get("timestamp", "?")
        etype = ev.get("type", "?")
        actor = ev.get("actor", {})
        actor_display = actor.get("display_name") or actor.get("login") or actor.get("type", "?")
        note = ev.get("data", {}).get("note", "")
        lines.append(f"- `{ts}` **{etype}** by {actor_display}" + (f" — {note}" if note else ""))
    lines.append(f"")
    lines.append(f"---")
    lines.append(f"")
    lines.append(f"## 🚀 Agent Operating Instructions")
    lines.append(f"")
    lines.append(f"1. **TAP Protocol** governs all decisions: Policy > Authority > Truth.")
    lines.append(f"2. **Never output secrets.** Use vault_ref names only.")
    lines.append(f"3. **Validate** new events against `event.schema.json` before appending.")
    lines.append(f"4. **Append-only** — never modify or delete existing event lines.")
    lines.append(f"5. **After appending events:** run `bash scripts/memory_generate.sh` to refresh.")
    lines.append(f"6. **Self-evolution:** After each significant task, record a `agent.decision.recorded` event.")
    lines.append(f"7. **Self-reflection:** Every ~10 tasks, run the full reflection protocol.")
    lines.append(f"8. **Login-time sync:** Run `bash scripts/install-hooks.sh --profile` once per machine.")
    lines.append(f"9. **Cloud sync:** Run `bash scripts/cloud-sync.sh` if cloud_sync is configured.")
    lines.append(f"10. **Full context:** See `.infinity/AGENT_ENTRYPOINT.md` for complete onboarding.")
    lines.append(f"")
    lines.append(f"---")
    lines.append(f"")
    lines.append(f"*Auto-generated by `snapshot_builder.py`. Regenerate: `bash scripts/memory_generate.sh`*")
    lines.append(f"")

    return "\n".join(lines)


def build_rehydration_bundle(snapshot: dict) -> str:
    """Build a compact rehydration bundle for pasting into ChatGPT/Copilot mobile."""
    repo = snapshot["repo"]
    summary = snapshot["summary"]
    tap = snapshot["protocols"]["tap"]
    ds = snapshot["protocols"]["design_standard"]
    gen_at = snapshot["generated_at"]
    digest = snapshot["events_digest"]

    lines = []
    lines.append("=" * 60)
    lines.append("INFINITY CORE MEMORY — REHYDRATION BUNDLE")
    lines.append("=" * 60)
    lines.append(f"Generated: {gen_at}")
    lines.append(f"Repo: {repo['owner']}/{repo['name']} (branch: {repo['default_branch']})")
    lines.append(f"Status: {summary['status']}")
    lines.append("")
    lines.append("IDENTITY")
    lines.append("--------")
    lines.append(f"You are Overseer-Prime, the Sovereign Architect of Infinity X One Systems.")
    lines.append(f"{summary['description']}")
    lines.append("")
    lines.append("TAP PROTOCOL (THE LAW)")
    lines.append("----------------------")
    lines.append(f"Resolution order: {' > '.join(tap['order'])}")
    lines.append("1. Policy  — Rules in .infinity/memory/policies/ override everything.")
    lines.append("2. Authority — Explicit grants from verified operators.")
    lines.append("3. Truth   — Observable facts: logs, code, snapshots.")
    lines.append("")
    lines.append(f"DESIGN STANDARD: {ds['name']}")
    lines.append("-" * (len(ds['name']) + 18))
    for p in ds["principles"]:
        lines.append(f"  * {p}")
    lines.append("")
    lines.append("REPOSITORY INVENTORY")
    lines.append("--------------------")
    for r in snapshot.get("repository_inventory", []):
        lines.append(f"  {r['owner']}/{r['name']} — {r['purpose']} [{r['status']}]")
    lines.append("")

    if snapshot.get("domains"):
        lines.append("DOMAINS")
        lines.append("-------")
        for d in snapshot["domains"]:
            lines.append(f"  {d['name']} ({d['status']})")
        lines.append("")

    if snapshot.get("tunnels"):
        lines.append("TUNNELS")
        lines.append("-------")
        for t in snapshot["tunnels"]:
            url_part = f" -> {t['public_url']}" if t.get("public_url") else ""
            lines.append(f"  {t['name']} ({t['type']}, {t['status']}){url_part}")
        lines.append("")

    if snapshot.get("services"):
        lines.append("SERVICES")
        lines.append("--------")
        for s in snapshot["services"]:
            ep = f" @ {s['endpoint']}" if s.get("endpoint") else ""
            lines.append(f"  {s['name']} ({s['type']}, {s['status']}){ep}")
        lines.append("")

    lines.append("MEMORY DIGEST")
    lines.append("-------------")
    lines.append(f"  Total events: {digest['total_events']}")
    lines.append(f"  Last event:   {digest.get('last_event_timestamp', 'N/A')}")
    lines.append("")
    lines.append("RECENT EVENTS (last 5)")
    lines.append("----------------------")
    for ev in snapshot.get("last_events", [])[-5:]:
        ts = ev.get("timestamp", "?")
        etype = ev.get("type", "?")
        actor = ev.get("actor", {})
        actor_display = actor.get("display_name") or actor.get("login") or actor.get("type", "?")
        lines.append(f"  {ts} | {etype} | {actor_display}")
    lines.append("")
    lines.append("INSTRUCTIONS FOR THIS SESSION")
    lines.append("------------------------------")
    lines.append("1. Apply TAP Protocol to all decisions.")
    lines.append("2. Never output raw secrets.")
    lines.append("3. Validate events against .infinity/memory/schemas/event.schema.json.")
    lines.append("4. Append events to .infinity/memory/events/<YYYY-MM>.ndjson.")
    lines.append("5. Run 'bash scripts/memory_generate.sh' after event writes.")
    lines.append("6. See .infinity/AGENT_ENTRYPOINT.md for full context.")
    lines.append("")
    lines.append("=" * 60)
    lines.append("END OF REHYDRATION BUNDLE")
    lines.append("=" * 60)
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main() -> int:
    parser = argparse.ArgumentParser(
        description="Infinity Core Memory — Snapshot Builder"
    )
    parser.add_argument("--dry-run", action="store_true",
                        help="Run all steps but do not write output files.")
    parser.add_argument("--print", action="store_true",
                        help="Print rehydration bundle to stdout (implies no file writes for stdout).")
    parser.add_argument("--validate-only", action="store_true",
                        help="Only validate events; exit 0 if valid, 1 if invalid.")
    parser.add_argument("--verbose", action="store_true",
                        help="Verbose logging.")
    args = parser.parse_args()

    verbose = args.verbose

    log("Starting snapshot builder...", verbose=verbose)

    # Load schemas
    if not EVENT_SCHEMA_PATH.exists():
        log(f"ERROR: Event schema not found at {EVENT_SCHEMA_PATH}")
        return 1

    with open(EVENT_SCHEMA_PATH) as f:
        event_schema = json.load(f)

    # Load events
    events = load_events(verbose=verbose)
    log(f"Loaded {len(events)} event(s).", verbose=verbose)

    # Validate events
    all_valid = validate_all_events(events, event_schema, verbose=verbose)
    if not all_valid:
        log("ERROR: Event validation failed. Fix events and retry.")
        return 1

    log("All events valid.", verbose=verbose)

    if args.validate_only:
        log("--validate-only mode: All events valid. Exiting.")
        return 0

    # Load redaction rules
    redaction_rules = load_redaction_rules()
    log(f"Loaded {len(redaction_rules)} redaction rule(s).", verbose=verbose)

    # Build snapshot
    snapshot = build_snapshot(events, redaction_rules, verbose=verbose)

    if args.print:
        bundle = build_rehydration_bundle(snapshot)
        print(bundle)

    if args.dry_run:
        log("--dry-run mode: Skipping file writes.")
        log("Snapshot generation succeeded (dry run).")
        return 0

    # Write outputs
    SNAPSHOTS_DIR.mkdir(parents=True, exist_ok=True)
    ACTIVE_MEMORY_PATH.parent.mkdir(parents=True, exist_ok=True)

    latest_json_path = SNAPSHOTS_DIR / "latest.json"
    latest_md_path = SNAPSHOTS_DIR / "latest.md"

    with open(latest_json_path, "w", encoding="utf-8") as f:
        json.dump(snapshot, f, indent=2, ensure_ascii=False)
        f.write("\n")
    log(f"Wrote {latest_json_path}", verbose=verbose)

    md_content = snapshot_to_markdown(snapshot)
    with open(latest_md_path, "w", encoding="utf-8") as f:
        f.write(md_content)
    log(f"Wrote {latest_md_path}", verbose=verbose)

    active_memory = build_active_memory(snapshot)
    with open(ACTIVE_MEMORY_PATH, "w", encoding="utf-8") as f:
        f.write(active_memory)
    log(f"Wrote {ACTIVE_MEMORY_PATH}", verbose=verbose)

    log("Snapshot builder completed successfully.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
