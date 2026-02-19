#!/usr/bin/env bash
# ==============================================================================
# Infinity Core Memory — Rehydration Script (Bash)
# ==============================================================================
# Usage:
#   bash scripts/rehydrate.sh [--print] [--verbose]
#
# Flags:
#   --print    Print the rehydration bundle to stdout for copy/paste into
#              ChatGPT, Copilot mobile, or other AI agents.
#              Without --print, outputs a summary and reminds you where to
#              find ACTIVE_MEMORY.md.
#   --verbose  Verbose output.
#
# Description:
#   Ensures that the memory snapshot is fresh (regenerates if stale or missing),
#   then either prints the rehydration bundle or instructs the user on how to
#   rehydrate the AI agent manually.
#
#   For GitHub Copilot (VS Code): memory is loaded automatically via
#   .github/copilot-instructions.md — no manual step needed.
#
#   For ChatGPT / Copilot Mobile: use --print and paste the output.
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

ACTIVE_MEMORY="${REPO_ROOT}/.infinity/ACTIVE_MEMORY.md"
LATEST_JSON="${REPO_ROOT}/.infinity/memory/snapshots/latest.json"

PRINT_MODE=false
VERBOSE=false

for arg in "$@"; do
    case "$arg" in
        --print) PRINT_MODE=true ;;
        --verbose) VERBOSE=true ;;
        *) echo "[rehydrate] Unknown argument: $arg"; exit 1 ;;
    esac
done

log() {
    if [[ "${VERBOSE}" == "true" ]]; then
        echo "[rehydrate] $1" >&2
    fi
}

echo "[rehydrate] Infinity Core Memory — Rehydration Script"
echo "[rehydrate] Timestamp: $(date -u +"%Y-%m-%dT%H:%M:%SZ")"

# Check if snapshot exists and is recent enough (within 24 hours)
NEEDS_REGEN=false
if [[ ! -f "${LATEST_JSON}" ]]; then
    echo "[rehydrate] Snapshot not found. Regenerating..."
    NEEDS_REGEN=true
else
    # Check if older than 24 hours
    if command -v python3 &>/dev/null; then
        SNAPSHOT_AGE=$(python3 -c "
import json, sys
from datetime import datetime, timezone
try:
    with open('${LATEST_JSON}') as f:
        s = json.load(f)
    gen = datetime.fromisoformat(s['generated_at'].replace('Z','+00:00'))
    age = (datetime.now(timezone.utc) - gen).total_seconds()
    print(int(age))
except Exception as e:
    print(999999)
" 2>/dev/null || echo "999999")
        if [[ "${SNAPSHOT_AGE}" -gt 86400 ]]; then
            echo "[rehydrate] Snapshot is stale (age: ${SNAPSHOT_AGE}s). Regenerating..."
            NEEDS_REGEN=true
        else
            log "Snapshot age: ${SNAPSHOT_AGE}s (within 24h)"
        fi
    fi
fi

if [[ "${NEEDS_REGEN}" == "true" ]]; then
    bash "${SCRIPT_DIR}/memory_generate.sh" ${VERBOSE:+--verbose}
fi

if [[ "${PRINT_MODE}" == "true" ]]; then
    # Run snapshot builder in --print mode (prints bundle to stdout)
    PYTHON_BIN="python3"
    if ! command -v python3 &>/dev/null; then
        PYTHON_BIN="python"
    fi
    cd "${REPO_ROOT}"
    "${PYTHON_BIN}" scripts/snapshot_builder.py --print --dry-run
else
    echo ""
    echo "══════════════════════════════════════════════════════════════"
    echo "  INFINITY CORE MEMORY — REHYDRATION READY"
    echo "══════════════════════════════════════════════════════════════"
    echo ""
    echo "  Memory artifacts are fresh and available:"
    echo ""
    echo "  📄 ACTIVE_MEMORY.md (human-readable, compact):"
    echo "     ${ACTIVE_MEMORY}"
    echo ""
    echo "  📦 latest.json (machine-readable, full snapshot):"
    echo "     ${LATEST_JSON}"
    echo ""
    echo "  📋 latest.md (human-readable, full snapshot):"
    echo "     ${REPO_ROOT}/.infinity/memory/snapshots/latest.md"
    echo ""
    echo "  ─────────────────────────────────────────────────────────"
    echo "  HOW TO REHYDRATE AN AI AGENT:"
    echo ""
    echo "  GitHub Copilot (VS Code):"
    echo "    Automatic via .github/copilot-instructions.md"
    echo ""
    echo "  ChatGPT / Copilot Mobile:"
    echo "    Run: bash scripts/rehydrate.sh --print"
    echo "    Then paste the output into a new conversation."
    echo ""
    echo "  Custom API Agent:"
    echo "    Load .infinity/memory/snapshots/latest.json at session start."
    echo "══════════════════════════════════════════════════════════════"
    echo ""
fi
