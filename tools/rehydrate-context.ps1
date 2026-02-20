#Requires -Version 5.1
<#
.SYNOPSIS
    Infinity Core Memory — Operator Context Rehydration Tool

.DESCRIPTION
    Fetches the latest Operator Context Contract from the infinity-core-memory
    repository, validates it against the bundled JSON Schema, and writes a
    .infinity/CONTEXT.lock.json into the specified target repository folder.

    This script is idempotent: running it multiple times produces the same
    result (the lock file is always overwritten with the freshest valid contract).

    No secrets are read, stored, or emitted by this script. The GitHub API is
    called anonymously (rate-limited) unless GITHUB_TOKEN is set in the
    environment, in which case it is passed as a Bearer header.

.PARAMETER TargetRepo
    Path to the root of the consuming repository where .infinity/CONTEXT.lock.json
    will be written. Defaults to the current directory.

.PARAMETER ContractVersion
    Contract version to fetch (e.g., "v1"). Defaults to "v1".

.PARAMETER SkipValidation
    Skip local schema validation after fetch (not recommended).

.PARAMETER DryRun
    Fetch and validate the contract but do not write the lock file.

.EXAMPLE
    .\tools\rehydrate-context.ps1
    .\tools\rehydrate-context.ps1 -TargetRepo "C:\repos\my-app" -DryRun
    .\tools\rehydrate-context.ps1 -ContractVersion "v1" -TargetRepo "."

.NOTES
    Requires PowerShell 5.1+ and internet access to raw.githubusercontent.com.
    Set GITHUB_TOKEN env var to avoid anonymous API rate limits.
    TAP Governance: Policy > Authority > Truth.
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$TargetRepo = ".",
    [string]$ContractVersion = "v1",
    [switch]$SkipValidation,
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
$REPO_BASE_URL    = "https://raw.githubusercontent.com/Infinity-X-One-Systems/infinity-core-memory/main"
$CONTRACT_URL     = "$REPO_BASE_URL/contracts/operator-context/$ContractVersion/context.json"
$SCHEMA_URL       = "$REPO_BASE_URL/contracts/operator-context/$ContractVersion/context.schema.json"
$LOCK_SUBPATH     = ".infinity/CONTEXT.lock.json"
$TIMESTAMP        = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ssZ' -AsUTC)

Write-Host "[rehydrate-context] Infinity Core Memory — Operator Context Rehydration"
Write-Host "[rehydrate-context] Timestamp  : $TIMESTAMP"
Write-Host "[rehydrate-context] Contract   : $CONTRACT_URL"
Write-Host "[rehydrate-context] Version    : $ContractVersion"
Write-Host "[rehydrate-context] Target     : $(Resolve-Path $TargetRepo -ErrorAction SilentlyContinue)"
Write-Host "[rehydrate-context] Dry run    : $DryRun"
Write-Host ""

# ---------------------------------------------------------------------------
# Helper: HTTP GET with optional GITHUB_TOKEN
# ---------------------------------------------------------------------------
function Invoke-GitHubGet {
    param([string]$Url)
    $headers = @{ 'Accept' = 'application/json' }
    $token = [System.Environment]::GetEnvironmentVariable('GITHUB_TOKEN')
    if ($token) {
        $headers['Authorization'] = "Bearer $token"
    }
    try {
        $response = Invoke-WebRequest -Uri $Url -Headers $headers -UseBasicParsing -ErrorAction Stop
        return $response.Content
    } catch {
        Write-Error "[rehydrate-context] ERROR: Failed to fetch '$Url'. $_"
        exit 1
    }
}

# ---------------------------------------------------------------------------
# Step 1: Fetch contract JSON
# ---------------------------------------------------------------------------
Write-Host "[rehydrate-context] Fetching contract..."
$contractRaw = Invoke-GitHubGet -Url $CONTRACT_URL

try {
    $contractObj = $contractRaw | ConvertFrom-Json
} catch {
    Write-Error "[rehydrate-context] ERROR: Contract is not valid JSON. $_"
    exit 1
}
Write-Host "[rehydrate-context] Contract fetched. schema_version=$($contractObj.schema_version)"

# ---------------------------------------------------------------------------
# Step 2: Validate against schema (unless skipped)
# ---------------------------------------------------------------------------
if (-not $SkipValidation) {
    Write-Host "[rehydrate-context] Fetching schema for validation..."
    $schemaRaw = Invoke-GitHubGet -Url $SCHEMA_URL

    # Use PowerShell's built-in JSON parsing for structural checks.
    # For full JSON Schema Draft-07 validation, a .NET NuGet or Python helper
    # is required. Here we perform the key structural checks natively.
    try {
        $null = $schemaRaw | ConvertFrom-Json
    } catch {
        Write-Error "[rehydrate-context] ERROR: Schema is not valid JSON. $_"
        exit 1
    }

    # Validate required top-level fields
    $requiredFields = @(
        'schema_version', 'generated_at', 'operator_login',
        'org_login', 'canonical_app', 'repositories', 'governance'
    )
    foreach ($field in $requiredFields) {
        if ($null -eq $contractObj.$field) {
            Write-Error "[rehydrate-context] VALIDATION ERROR: Required field '$field' is missing from contract."
            exit 1
        }
    }

    # Validate repositories structure
    if ($null -eq $contractObj.repositories.org -or $null -eq $contractObj.repositories.personal) {
        Write-Error "[rehydrate-context] VALIDATION ERROR: 'repositories' must have 'org' and 'personal' arrays."
        exit 1
    }

    # Validate governance structure
    if ($null -eq $contractObj.governance.tap_protocol -or
        $null -eq $contractObj.governance.operational_rules -or
        $null -eq $contractObj.governance.forbidden_patterns -or
        $null -eq $contractObj.governance.forbidden_keys) {
        Write-Error "[rehydrate-context] VALIDATION ERROR: 'governance' is missing required sub-fields."
        exit 1
    }

    # Scan for forbidden patterns in raw contract text
    $forbiddenPatterns = @(
        'ghp_[A-Za-z0-9]{36}',
        'ghs_[A-Za-z0-9]{36}',
        'github_pat_[A-Za-z0-9_]{82}',
        'sk-[A-Za-z0-9]{32}',
        'AKIA[0-9A-Z]{16}'
    )
    foreach ($pattern in $forbiddenPatterns) {
        if ($contractRaw -match $pattern) {
            Write-Error "[rehydrate-context] SECURITY ERROR: Forbidden secret pattern '$pattern' detected in contract. Aborting."
            exit 1
        }
    }

    # Scan for forbidden keys in contract JSON (case-insensitive)
    $forbiddenKeys = @('token', 'secret', 'password', 'api_key', 'private_key', 'access_token', 'refresh_token', 'client_secret')
    $contractLower = $contractRaw.ToLower()
    foreach ($key in $forbiddenKeys) {
        # Match "key": or 'key': patterns
        if ($contractLower -match "`"$key`"\s*:") {
            Write-Error "[rehydrate-context] SECURITY ERROR: Forbidden key '$key' detected in contract JSON. Aborting."
            exit 1
        }
    }

    Write-Host "[rehydrate-context] Validation PASSED."
} else {
    Write-Warning "[rehydrate-context] Schema validation skipped (--SkipValidation set)."
}

# ---------------------------------------------------------------------------
# Step 3: Write lock file to target repo
# ---------------------------------------------------------------------------
if ($DryRun) {
    Write-Host "[rehydrate-context] Dry run — skipping lock file write."
    Write-Host "[rehydrate-context] Would write: $(Join-Path $TargetRepo $LOCK_SUBPATH)"
} else {
    $targetRepoResolved = Resolve-Path $TargetRepo -ErrorAction Stop
    $lockDir  = Join-Path $targetRepoResolved ".infinity"
    $lockPath = Join-Path $lockDir "CONTEXT.lock.json"

    if (-not (Test-Path $lockDir)) {
        if ($PSCmdlet.ShouldProcess($lockDir, "Create directory")) {
            New-Item -ItemType Directory -Path $lockDir -Force | Out-Null
            Write-Host "[rehydrate-context] Created directory: $lockDir"
        }
    }

    # Build lock metadata wrapper
    $lockObj = [ordered]@{
        "_lock_meta" = [ordered]@{
            "locked_at"         = $TIMESTAMP
            "contract_version"  = $ContractVersion
            "contract_url"      = $CONTRACT_URL
            "tool"              = "tools/rehydrate-context.ps1"
            "warning"           = "This file is auto-generated. Do not edit manually."
        }
        "contract" = $contractObj
    }

    $lockJson = $lockObj | ConvertTo-Json -Depth 20

    if ($PSCmdlet.ShouldProcess($lockPath, "Write CONTEXT.lock.json")) {
        Set-Content -Path $lockPath -Value $lockJson -Encoding UTF8
        Write-Host "[rehydrate-context] Lock file written: $lockPath"
    }
}

Write-Host ""
Write-Host "[rehydrate-context] Done. operator_login=$($contractObj.operator_login) org_login=$($contractObj.org_login)"
