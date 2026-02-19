#Requires -Version 5.1
<#
.SYNOPSIS
    Infinity Core Memory - Hook & Profile Installer (PowerShell)

.DESCRIPTION
    Installs:
      1. Git hooks (post-merge) for auto-regeneration after pull/merge
      2. PowerShell profile fragment for login-time memory status and aliases

.PARAMETER Profile
    Also install PowerShell profile fragment (login-time memory).

.PARAMETER ProfileOnly
    Only install PowerShell profile fragment, skip git hooks.

.PARAMETER Uninstall
    Remove all installed hooks and profile fragments.

.EXAMPLE
    .\scripts\install-hooks.ps1                  # git hooks only
    .\scripts\install-hooks.ps1 -Profile          # git hooks + profile
    .\scripts\install-hooks.ps1 -ProfileOnly       # profile only
    .\scripts\install-hooks.ps1 -Uninstall         # remove everything

.NOTES
    Designed for Windows with Git for Windows. Requires Python 3.9+.
    Default working path: C:\AI or any repo root.
#>

[CmdletBinding()]
param(
    [switch]$Profile,
    [switch]$ProfileOnly,
    [switch]$Uninstall
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptDir  = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot   = Split-Path -Parent $ScriptDir
$GitHooksDir = Join-Path $RepoRoot ".git\hooks"
$ProfileMarker    = "# >>> infinity-core-memory >>>"
$ProfileMarkerEnd = "# <<< infinity-core-memory <<<"

$InstallHooks   = -not $ProfileOnly
$InstallProfile = $Profile -or $ProfileOnly

Write-Host "[install-hooks] Infinity Core Memory — Hook & Profile Installer (PowerShell)"
Write-Host "[install-hooks] Repo root: $RepoRoot"

# --------------------------------------------------------------------------
# Uninstall
# --------------------------------------------------------------------------
if ($Uninstall) {
    Write-Host "[install-hooks] Uninstalling..."

    foreach ($hook in @('post-merge', 'post-checkout')) {
        $hookPath = Join-Path $GitHooksDir $hook
        if ((Test-Path $hookPath) -and (Select-String -Path $hookPath -Pattern "infinity-core-memory" -Quiet)) {
            Remove-Item $hookPath -Force
            Write-Host "[install-hooks] Removed git hook: $hook"
        }
    }

    if ($PROFILE -and (Test-Path $PROFILE)) {
        $content = Get-Content $PROFILE -Raw -ErrorAction SilentlyContinue
        if ($content -and $content.Contains($ProfileMarker)) {
            $pattern = "(?s)$([regex]::Escape($ProfileMarker)).*?$([regex]::Escape($ProfileMarkerEnd))\r?\n?"
            $newContent = [regex]::Replace($content, $pattern, '')
            Set-Content $PROFILE $newContent -Encoding UTF8
            Write-Host "[install-hooks] Removed profile fragment from $PROFILE"
        }
    }

    Write-Host "[install-hooks] Uninstall complete."
    exit 0
}

# --------------------------------------------------------------------------
# Git Hooks
# --------------------------------------------------------------------------
if ($InstallHooks) {
    if (-not (Test-Path $GitHooksDir)) {
        Write-Error "[install-hooks] ERROR: Not a git repository (no .git/hooks directory)."
        exit 1
    }

    # post-merge hook (runs after git pull / git merge)
    $postMergePath = Join-Path $GitHooksDir "post-merge"
    @"
#!/usr/bin/env bash
# infinity-core-memory: auto-regenerate memory after merge/pull
set -euo pipefail
REPO_ROOT="`$(git rev-parse --show-toplevel)"
if [[ -f "`${REPO_ROOT}/scripts/memory_generate.sh" ]]; then
    echo "[memory] Regenerating memory after merge..."
    bash "`${REPO_ROOT}/scripts/memory_generate.sh" 2>&1 | tail -3
fi
"@ | Set-Content $postMergePath -Encoding UTF8
    Write-Host "[install-hooks] ✓ Installed post-merge hook"

    # post-checkout hook
    $postCheckoutPath = Join-Path $GitHooksDir "post-checkout"
    @"
#!/usr/bin/env bash
# infinity-core-memory: show memory status on branch switch
REPO_ROOT="`$(git rev-parse --show-toplevel)"
LATEST_JSON="`${REPO_ROOT}/.infinity/memory/snapshots/latest.json"
if [[ -f "`${LATEST_JSON}" ]] && command -v python3 &>/dev/null; then
    GEN_AT=`$(python3 -c "
import json
try:
    with open('`${LATEST_JSON}') as f:
        s = json.load(f)
    print(s.get('generated_at','?')[:19])
except: print('unknown')
" 2>/dev/null)
    echo "[memory] Snapshot current as of: `${GEN_AT}"
fi
"@ | Set-Content $postCheckoutPath -Encoding UTF8
    Write-Host "[install-hooks] ✓ Installed post-checkout hook"
}

# --------------------------------------------------------------------------
# PowerShell Profile Fragment
# --------------------------------------------------------------------------
if ($InstallProfile) {
    $profilePath = $PROFILE
    if (-not (Test-Path $profilePath)) {
        New-Item -ItemType File -Path $profilePath -Force | Out-Null
    }

    $existingContent = Get-Content $profilePath -Raw -ErrorAction SilentlyContinue
    if ($existingContent -and $existingContent.Contains($ProfileMarker)) {
        Write-Host "[install-hooks] ✓ Profile fragment already installed in $profilePath (skipping)"
    } else {
        $fragment = @"

$ProfileMarker
# Infinity Core Memory — Auto-loaded on PowerShell start
# Repo: $RepoRoot
# To uninstall: .\scripts\install-hooks.ps1 -Uninstall
`$env:INFINITY_MEMORY_REPO = "$RepoRoot"

function _IxCheckMemory {
    `$latestJson = "`$env:INFINITY_MEMORY_REPO\.infinity\memory\snapshots\latest.json"
    if (-not (Test-Path `$latestJson)) {
        Write-Host "🔴 [IX] Memory snapshot missing. Run: ix-sync" -ForegroundColor Red
        return
    }
    `$age = python3 -c @"
import json
from datetime import datetime, timezone
try:
    with open(r'`$latestJson') as f: s = json.load(f)
    gen = datetime.fromisoformat(s['generated_at'].replace('Z','+00:00'))
    print(int((datetime.now(timezone.utc) - gen).total_seconds()))
except: print(999999)
"@ 2>`$null
    `$events = python3 -c @"
import json
try:
    with open(r'`$latestJson') as f: s = json.load(f)
    print(s['events_digest']['total_events'])
except: print('?')
"@ 2>`$null
    if ([int]`$age -gt 86400) {
        Write-Host "🟡 [IX] Memory stale. Auto-regenerating..." -ForegroundColor Yellow
        & powershell -ExecutionPolicy Bypass -File "$RepoRoot\scripts\memory_generate.ps1" | Out-Null
        Write-Host "✅ [IX] Memory refreshed. Events: `$events" -ForegroundColor Green
    } else {
        `$ageMin = [int]`$age / 60
        Write-Host "🟢 [IX] Memory fresh (`${ageMin}m ago | `$events events)" -ForegroundColor Green
    }
}

_IxCheckMemory 2>`$null

function ix-status { python3 "$RepoRoot\scripts\snapshot_builder.py" --validate-only --verbose 2>&1 }
function ix-sync   { & powershell -ExecutionPolicy Bypass -File "$RepoRoot\scripts\memory_generate.ps1"; Write-Host "✅ Memory synced." }
function ix-rehydrate { & powershell -ExecutionPolicy Bypass -File "$RepoRoot\scripts\rehydrate.ps1" -Print }
function ix-health { python3 "$RepoRoot\scripts\snapshot_builder.py" --validate-only --verbose 2>&1 }
function ix-cd     { Set-Location "$RepoRoot" }
$ProfileMarkerEnd
"@
        Add-Content $profilePath $fragment -Encoding UTF8
        Write-Host "[install-hooks] ✓ Installed profile fragment in $profilePath"
        Write-Host "[install-hooks] 💡 Restart PowerShell or run: . `$PROFILE"
    }
}

Write-Host ""
Write-Host "[install-hooks] ✅ Installation complete."
if ($InstallHooks)   { Write-Host "[install-hooks]   • Git post-merge hook (auto-regenerate after git pull)" }
if ($InstallHooks)   { Write-Host "[install-hooks]   • Git post-checkout hook (memory status on branch switch)" }
if ($InstallProfile) { Write-Host "[install-hooks]   • PowerShell profile fragment (login-time memory status + aliases)" }
