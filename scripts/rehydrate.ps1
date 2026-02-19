#Requires -Version 5.1
<#
.SYNOPSIS
    Infinity Core Memory - Rehydration Script (PowerShell)

.DESCRIPTION
    Ensures the memory snapshot is fresh, then either:
    - Prints the rehydration bundle to stdout (use -Print to copy/paste into
      ChatGPT, Copilot Mobile, or other AI agents), or
    - Displays guidance on where to find memory artifacts.

    For GitHub Copilot (VS Code): memory is loaded automatically via
    .github/copilot-instructions.md — no manual step needed.

    For ChatGPT / Copilot Mobile: use -Print and paste the output.

.PARAMETER Print
    Print the rehydration bundle to stdout for copy/paste.

.PARAMETER SkipRegen
    Skip regeneration check even if snapshot is stale.

.EXAMPLE
    .\scripts\rehydrate.ps1
    .\scripts\rehydrate.ps1 -Print
    .\scripts\rehydrate.ps1 -Print -SkipRegen

.NOTES
    Requires Python 3.9+ and `pip install -r scripts\requirements.txt`
    Designed to work from C:\AI or any repo root.
#>

[CmdletBinding()]
param(
    [switch]$Print,
    [switch]$SkipRegen
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir

$ActiveMemoryPath = Join-Path $RepoRoot ".infinity\ACTIVE_MEMORY.md"
$LatestJsonPath   = Join-Path $RepoRoot ".infinity\memory\snapshots\latest.json"
$LatestMdPath     = Join-Path $RepoRoot ".infinity\memory\snapshots\latest.md"

Write-Host "[rehydrate] Infinity Core Memory — Rehydration Script (PowerShell)"
Write-Host "[rehydrate] Timestamp: $(Get-Date -Format 'yyyy-MM-ddTHH:mm:ssZ' -AsUTC)"

# Find Python
$PythonBin = $null
foreach ($candidate in @('python3', 'python', 'py')) {
    try {
        $version = & $candidate --version 2>&1
        if ($LASTEXITCODE -eq 0) {
            $PythonBin = $candidate
            break
        }
    } catch { }
}

if (-not $PythonBin) {
    Write-Error "[rehydrate] ERROR: Python not found. Install Python 3.9+."
    exit 1
}

# Determine if regeneration is needed
$NeedsRegen = $false

if (-not (Test-Path $LatestJsonPath)) {
    Write-Host "[rehydrate] Snapshot not found. Regenerating..."
    $NeedsRegen = $true
} elseif (-not $SkipRegen) {
    # Check age of snapshot
    $ageSeconds = & $PythonBin -c @"
import json, sys
from datetime import datetime, timezone
try:
    with open(r'$LatestJsonPath') as f:
        s = json.load(f)
    gen = datetime.fromisoformat(s['generated_at'].replace('Z','+00:00'))
    age = (datetime.now(timezone.utc) - gen).total_seconds()
    print(int(age))
except Exception:
    print(999999)
"@ 2>&1

    if ([int]$ageSeconds -gt 86400) {
        Write-Host "[rehydrate] Snapshot is stale (age: ${ageSeconds}s). Regenerating..."
        $NeedsRegen = $true
    } else {
        Write-Verbose "[rehydrate] Snapshot age: ${ageSeconds}s (within 24h)"
    }
}

if ($NeedsRegen) {
    Set-Location $RepoRoot
    & powershell -ExecutionPolicy Bypass -File "$ScriptDir\memory_generate.ps1"
    if ($LASTEXITCODE -ne 0) {
        Write-Error "[rehydrate] Memory generation failed."
        exit $LASTEXITCODE
    }
}

Set-Location $RepoRoot

if ($Print) {
    # Print rehydration bundle via snapshot builder
    & $PythonBin "scripts\snapshot_builder.py" --print --dry-run
    if ($LASTEXITCODE -ne 0) {
        Write-Error "[rehydrate] Failed to generate rehydration bundle."
        exit $LASTEXITCODE
    }
} else {
    Write-Host ""
    Write-Host "══════════════════════════════════════════════════════════════"
    Write-Host "  INFINITY CORE MEMORY — REHYDRATION READY"
    Write-Host "══════════════════════════════════════════════════════════════"
    Write-Host ""
    Write-Host "  Memory artifacts are fresh and available:"
    Write-Host ""
    Write-Host "  ACTIVE_MEMORY.md (human-readable, compact):"
    Write-Host "    $ActiveMemoryPath"
    Write-Host ""
    Write-Host "  latest.json (machine-readable, full snapshot):"
    Write-Host "    $LatestJsonPath"
    Write-Host ""
    Write-Host "  latest.md (human-readable, full snapshot):"
    Write-Host "    $LatestMdPath"
    Write-Host ""
    Write-Host "  ──────────────────────────────────────────────────────────"
    Write-Host "  HOW TO REHYDRATE AN AI AGENT:"
    Write-Host ""
    Write-Host "  GitHub Copilot (VS Code):"
    Write-Host "    Automatic via .github/copilot-instructions.md"
    Write-Host ""
    Write-Host "  ChatGPT / Copilot Mobile:"
    Write-Host "    Run: .\scripts\rehydrate.ps1 -Print"
    Write-Host "    Then paste the output into a new conversation."
    Write-Host ""
    Write-Host "  Custom API Agent:"
    Write-Host "    Load .infinity\memory\snapshots\latest.json at session start."
    Write-Host "══════════════════════════════════════════════════════════════"
    Write-Host ""
}
