#Requires -Version 5.1
<#
.SYNOPSIS
    Infinity Core Memory - Memory Generator (PowerShell)

.DESCRIPTION
    Generates memory snapshot artifacts:
      - .infinity/ACTIVE_MEMORY.md
      - .infinity/memory/snapshots/latest.json
      - .infinity/memory/snapshots/latest.md

.PARAMETER DryRun
    Run all steps but do not write output files.

.PARAMETER Print
    Print the rehydration bundle to stdout (no file writes).

.PARAMETER ValidateOnly
    Only validate events; exit 0 if valid, 1 if invalid.

.PARAMETER Verbose
    Enable verbose logging.

.EXAMPLE
    .\scripts\memory_generate.ps1
    .\scripts\memory_generate.ps1 -DryRun
    .\scripts\memory_generate.ps1 -Print
    .\scripts\memory_generate.ps1 -ValidateOnly

.NOTES
    Requires Python 3.9+ and `pip install -r scripts\requirements.txt`
    Default working directory assumed: C:\AI (Windows) or repo root.
#>

[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$Print,
    [switch]$ValidateOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Resolve repo root (parent of this script's directory)
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir

Write-Host "[memory_generate] Repo root: $RepoRoot"
Write-Host "[memory_generate] Timestamp: $(Get-Date -Format 'yyyy-MM-ddTHH:mm:ssZ' -AsUTC)"

Set-Location $RepoRoot

# Find Python
$PythonBin = $null
foreach ($candidate in @('python3', 'python', 'py')) {
    try {
        $version = & $candidate --version 2>&1
        if ($LASTEXITCODE -eq 0) {
            $PythonBin = $candidate
            Write-Host "[memory_generate] Using Python: $version"
            break
        }
    } catch { }
}

if (-not $PythonBin) {
    Write-Error "[memory_generate] ERROR: Python not found. Install Python 3.9+."
    exit 1
}

# Ensure jsonschema is installed
$hasJsonschema = & $PythonBin -c "import jsonschema; print('ok')" 2>&1
if ($hasJsonschema -ne 'ok') {
    Write-Host "[memory_generate] Installing Python dependencies..."
    & $PythonBin -m pip install -r "scripts\requirements.txt" --quiet
}

# Build argument list
$args_list = @()
if ($DryRun)      { $args_list += '--dry-run' }
if ($Print)       { $args_list += '--print' }
if ($ValidateOnly){ $args_list += '--validate-only' }
if ($VerbosePreference -ne 'SilentlyContinue') { $args_list += '--verbose' }

& $PythonBin "scripts\snapshot_builder.py" @args_list

if ($LASTEXITCODE -ne 0) {
    Write-Error "[memory_generate] Snapshot builder failed with exit code $LASTEXITCODE."
    exit $LASTEXITCODE
}

Write-Host "[memory_generate] Done."
