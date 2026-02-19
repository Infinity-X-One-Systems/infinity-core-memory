#!/usr/bin/env bash
# ==============================================================================
# Infinity Core Memory — Memory System Test Suite
# ==============================================================================
# Runs a comprehensive local validation of the memory system.
#
# Usage:
#   bash scripts/test_memory_system.sh [--unit-only] [--verbose]
#
# Exit codes:
#   0 = all tests passed
#   1 = one or more tests failed
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

UNIT_ONLY=false
VERBOSE=false

for arg in "$@"; do
    case "$arg" in
        --unit-only) UNIT_ONLY=true ;;
        --verbose)   VERBOSE=true ;;
        --help|-h)
            sed -n '2,12p' "$0" | sed 's/^# //'
            exit 0
            ;;
        *) echo "[test] Unknown argument: $arg"; exit 1 ;;
    esac
done

PASS=0
FAIL=0
SKIP=0

log()  { echo "[test] $1"; }
logv() { [[ "${VERBOSE}" == "true" ]] && { echo "[test] $1"; } || true; }

pass() { echo "[test] ✅ PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "[test] ❌ FAIL: $1"; FAIL=$((FAIL + 1)); }
skip() { echo "[test] ⏭  SKIP: $1"; SKIP=$((SKIP + 1)); }

cd "${REPO_ROOT}"

PYTHON_BIN="python3"
command -v python3 &>/dev/null || PYTHON_BIN="python"

log "Infinity Core Memory — Test Suite"
log "Repo root: ${REPO_ROOT}"
log "Timestamp: $(date -u +"%Y-%m-%dT%H:%M:%SZ")"
log ""

# ==============================================================================
# Unit Tests (always run)
# ==============================================================================

# -----------------------------------------------------------------------
# Test U1: snapshot_builder.py importable
# -----------------------------------------------------------------------
log "U1: snapshot_builder.py importable"
if "${PYTHON_BIN}" -c "
import sys
sys.path.insert(0, 'scripts')
import importlib.util
spec = importlib.util.spec_from_file_location('snapshot_builder', 'scripts/snapshot_builder.py')
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
print('Loaded OK')
" 2>/dev/null | grep -q "Loaded OK"; then
    pass "U1: snapshot_builder.py is importable"
else
    fail "U1: snapshot_builder.py failed to import"
fi

# -----------------------------------------------------------------------
# Test U2: event schema file exists and is valid JSON
# -----------------------------------------------------------------------
log "U2: event.schema.json is valid JSON"
if "${PYTHON_BIN}" -c "
import json
with open('.infinity/memory/schemas/event.schema.json') as f:
    schema = json.load(f)
assert '\$schema' in schema or 'type' in schema or 'properties' in schema, 'Not a valid schema'
print('OK')
" 2>/dev/null | grep -q "OK"; then
    pass "U2: event.schema.json is valid JSON"
else
    fail "U2: event.schema.json is invalid"
fi

# -----------------------------------------------------------------------
# Test U3: snapshot schema file exists and is valid JSON
# -----------------------------------------------------------------------
log "U3: snapshot.schema.json is valid JSON"
if "${PYTHON_BIN}" -c "
import json
with open('.infinity/memory/schemas/snapshot.schema.json') as f:
    schema = json.load(f)
assert '\$schema' in schema or 'type' in schema or 'properties' in schema, 'Not a valid schema'
print('OK')
" 2>/dev/null | grep -q "OK"; then
    pass "U3: snapshot.schema.json is valid JSON"
else
    fail "U3: snapshot.schema.json is invalid"
fi

# -----------------------------------------------------------------------
# Test U4: redaction rules file is valid JSON
# -----------------------------------------------------------------------
log "U4: redaction-rules.json is valid JSON"
if "${PYTHON_BIN}" -c "
import json
with open('.infinity/memory/policies/redaction-rules.json') as f:
    rules = json.load(f)
assert isinstance(rules, (list, dict)), 'Unexpected format — expected list or dict'
print('OK')
" 2>/dev/null | grep -q "OK"; then
    pass "U4: redaction-rules.json is valid JSON"
else
    fail "U4: redaction-rules.json is invalid"
fi

# -----------------------------------------------------------------------
# Test U5: snapshot-config.json is valid JSON
# -----------------------------------------------------------------------
log "U5: snapshot-config.json is valid JSON"
if "${PYTHON_BIN}" -c "
import json
with open('.infinity/memory/snapshot-config.json') as f:
    config = json.load(f)
assert 'repo' in config, 'Missing repo key'
assert 'architecture' in config, 'Missing architecture key'
print('OK')
" 2>/dev/null | grep -q "OK"; then
    pass "U5: snapshot-config.json is valid JSON with required keys"
else
    fail "U5: snapshot-config.json is invalid or missing required keys"
fi

# -----------------------------------------------------------------------
# Test U6: All NDJSON event files are valid (one JSON object per line)
# -----------------------------------------------------------------------
log "U6: All NDJSON event files have valid JSON on each line"
NDJSON_FAIL=0
while IFS= read -r -d '' ndjson_file; do
    logv "  Checking: ${ndjson_file}"
    if "${PYTHON_BIN}" -c "
import json, sys
with open('${ndjson_file}') as f:
    for i, line in enumerate(f, 1):
        line = line.strip()
        if not line:
            continue
        try:
            json.loads(line)
        except json.JSONDecodeError as e:
            print(f'Line {i}: {e}', file=sys.stderr)
            sys.exit(1)
print('OK')
" 2>/dev/null | grep -q "OK"; then
        logv "  ✓ ${ndjson_file}"
    else
        echo "[test]   ✗ Invalid NDJSON: ${ndjson_file}"
        NDJSON_FAIL=1
    fi
done < <(find .infinity/memory/events -name "*.ndjson" -print0 2>/dev/null || true)

if [[ "${NDJSON_FAIL}" -eq 0 ]]; then
    pass "U6: All NDJSON event files have valid JSON"
else
    fail "U6: One or more NDJSON event files have invalid JSON"
fi

# -----------------------------------------------------------------------
# Test U7: ACTIVE_MEMORY.md exists and contains required sections
# -----------------------------------------------------------------------
log "U7: ACTIVE_MEMORY.md contains required sections"
if "${PYTHON_BIN}" -c "
from pathlib import Path
content = Path('.infinity/ACTIVE_MEMORY.md').read_text()
required = ['TAP Protocol', 'Repository Inventory', 'Technology Stack', 'Recent Events']
missing = [s for s in required if s not in content]
if missing:
    raise ValueError(f'Missing sections: {missing}')
print('OK')
" 2>/dev/null | grep -q "OK"; then
    pass "U7: ACTIVE_MEMORY.md has all required sections"
else
    fail "U7: ACTIVE_MEMORY.md is missing required sections"
fi

# -----------------------------------------------------------------------
# Test U8: latest.json has expected structure
# -----------------------------------------------------------------------
log "U8: latest.json has expected structure"
if "${PYTHON_BIN}" -c "
import json
from pathlib import Path
snap = json.loads(Path('.infinity/memory/snapshots/latest.json').read_text())
required = ['schema_version', 'generated_at', 'repo', 'events_digest']
missing = [k for k in required if k not in snap]
if missing:
    raise ValueError(f'Missing keys: {missing}')
assert snap['events_digest']['total_events'] >= 0
print('OK')
" 2>/dev/null | grep -q "OK"; then
    pass "U8: latest.json has correct structure"
else
    fail "U8: latest.json structure is invalid"
fi

if [[ "${UNIT_ONLY}" == "true" ]]; then
    log ""
    log "Unit-only mode. Skipping integration tests."
    log ""
    log "Results: ${PASS} passed, ${FAIL} failed, ${SKIP} skipped."
    [[ "${FAIL}" -eq 0 ]]
    exit $?
fi

# ==============================================================================
# Integration Tests (full system)
# ==============================================================================

# -----------------------------------------------------------------------
# Test I1: Schema validation via snapshot_builder
# -----------------------------------------------------------------------
log "I1: Schema validation via snapshot_builder --validate-only"
if "${PYTHON_BIN}" scripts/snapshot_builder.py --validate-only 2>&1 | grep -q "All events valid"; then
    pass "I1: Schema validation passed"
else
    fail "I1: Schema validation failed"
fi

# -----------------------------------------------------------------------
# Test I2: Dry-run generation (no file writes)
# -----------------------------------------------------------------------
log "I2: Dry-run snapshot generation"
DRY_OUTPUT=$("${PYTHON_BIN}" scripts/snapshot_builder.py --dry-run 2>&1 || true)
if echo "${DRY_OUTPUT}" | grep -q "Snapshot generation succeeded\|dry.run\|--dry-run"; then
    pass "I2: Dry-run generation succeeded"
else
    fail "I2: Dry-run generation failed"
    logv "${DRY_OUTPUT}"
fi

# -----------------------------------------------------------------------
# Test I3: Full generation (writes files)
# -----------------------------------------------------------------------
log "I3: Full snapshot generation"
if "${PYTHON_BIN}" scripts/snapshot_builder.py 2>&1 | grep -q "Snapshot builder completed"; then
    pass "I3: Full generation succeeded"
else
    fail "I3: Full generation failed"
fi

# -----------------------------------------------------------------------
# Test I4: Secret scan of artifacts
# -----------------------------------------------------------------------
log "I4: Secret scan of committed artifacts"
PATTERNS=(
    'ghp_[A-Za-z0-9]{36}'
    'ghs_[A-Za-z0-9]{36}'
    'sk-[A-Za-z0-9]{32,}'
    'AKIA[0-9A-Z]{16}'
    'xoxb-[0-9A-Za-z-]+'
)
SECRET_FOUND=0
for pattern in "${PATTERNS[@]}"; do
    if grep -rqE "${pattern}" \
        .infinity/ACTIVE_MEMORY.md \
        .infinity/memory/snapshots/ \
        .infinity/memory/events/ 2>/dev/null; then
        echo "[test]   ✗ Secret pattern found: ${pattern}"
        SECRET_FOUND=1
    fi
done
if [[ "${SECRET_FOUND}" -eq 0 ]]; then
    pass "I4: Secret scan — no patterns found"
else
    fail "I4: Secret scan — patterns detected"
fi

# -----------------------------------------------------------------------
# Test I5: Event count drift
# -----------------------------------------------------------------------
log "I5: Event count drift"
if "${PYTHON_BIN}" -c "
import json
from pathlib import Path

events_dir = Path('.infinity/memory/events')
snapshot_file = Path('.infinity/memory/snapshots/latest.json')

actual = sum(
    1 for f in events_dir.glob('*.ndjson')
    for line in open(f) if line.strip()
) if events_dir.exists() else 0

with open(snapshot_file) as f:
    snap = json.load(f)
recorded = snap['events_digest']['total_events']

diff = abs(actual - recorded)
print(f'Actual: {actual}, Recorded: {recorded}, Drift: {diff}')
if diff > 0:
    raise ValueError(f'Drift: {diff}')
print('OK')
" 2>/dev/null | grep -q "OK"; then
    pass "I5: No event count drift"
else
    fail "I5: Event count drift detected"
fi

# -----------------------------------------------------------------------
# Test I6: memory_generate.sh runs without errors
# -----------------------------------------------------------------------
log "I6: memory_generate.sh --validate-only"
MG_OUTPUT=$(bash scripts/memory_generate.sh --validate-only 2>&1 || true)
if echo "${MG_OUTPUT}" | grep -q "All events valid"; then
    pass "I6: memory_generate.sh works"
else
    fail "I6: memory_generate.sh validation failed"
    logv "${MG_OUTPUT}"
fi

# ==============================================================================
# Summary
# ==============================================================================
log ""
log "============================================================"
log "Test Suite Results"
log "============================================================"
log "  Passed: ${PASS}"
log "  Failed: ${FAIL}"
log "  Skipped: ${SKIP}"
log "============================================================"

if [[ "${FAIL}" -gt 0 ]]; then
    log "❌ ${FAIL} test(s) FAILED."
    exit 1
else
    log "✅ All ${PASS} tests PASSED."
fi
