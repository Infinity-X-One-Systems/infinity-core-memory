#!/usr/bin/env bash
# ==============================================================================
# Infinity Core Memory — Memory Generator (Bash)
# ==============================================================================
# Usage:
#   bash scripts/memory_generate.sh [--dry-run] [--print] [--validate-only] [--verbose]
#
# Flags:
#   --dry-run       Run all steps but do not write output files.
#   --print         Print the rehydration bundle to stdout (no file writes).
#   --validate-only Only validate events; exit 0 if valid, 1 if invalid.
#   --verbose       Verbose logging.
#
# Requirements:
#   - Python 3.9+
#   - pip install -r scripts/requirements.txt
# ==============================================================================

set -euo pipefail

# Resolve repo root (one level up from this script's directory)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo "[memory_generate] Repo root: ${REPO_ROOT}"
echo "[memory_generate] Timestamp: $(date -u +"%Y-%m-%dT%H:%M:%SZ")"

# Pass all arguments directly to snapshot_builder.py
cd "${REPO_ROOT}"

# Prefer python3, fall back to python
PYTHON_BIN="python3"
if ! command -v python3 &>/dev/null; then
    if command -v python &>/dev/null; then
        PYTHON_BIN="python"
    else
        echo "[memory_generate] ERROR: Python not found. Install Python 3.9+."
        exit 1
    fi
fi

echo "[memory_generate] Using Python: $("${PYTHON_BIN}" --version 2>&1)"

# Ensure jsonschema is available
if ! "${PYTHON_BIN}" -c "import jsonschema" 2>/dev/null; then
    echo "[memory_generate] Installing Python dependencies..."
    "${PYTHON_BIN}" -m pip install -r scripts/requirements.txt --quiet
fi

"${PYTHON_BIN}" scripts/snapshot_builder.py "$@"

echo "[memory_generate] Done."
