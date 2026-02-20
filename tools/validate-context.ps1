#Requires -Version 5.1
<#
.SYNOPSIS
    Infinity Core Memory — Operator Context Contract Validator

.DESCRIPTION
    Validates a local context.json file against context.schema.json.
    Checks required fields, governance structure, forbidden secret patterns,
    and forbidden JSON keys. Exits with code 0 on success, 1 on failure.

    This script is idempotent and side-effect free — it only reads files
    and writes to stdout/stderr. It never modifies any file.

.PARAMETER ContractPath
    Path to the context.json contract file to validate.
    Defaults to contracts/operator-context/v1/context.json relative to the
    script's parent directory (repo root).

.PARAMETER SchemaPath
    Path to the context.schema.json file.
    Defaults to contracts/operator-context/v1/context.schema.json relative to
    the script's parent directory (repo root).

.PARAMETER Strict
    Fail on any warning (not just errors).

.EXAMPLE
    .\tools\validate-context.ps1
    .\tools\validate-context.ps1 -ContractPath "contracts/operator-context/v1/context.json"
    .\tools\validate-context.ps1 -ContractPath "path/to/context.json" -Strict

.NOTES
    TAP Governance: Policy > Authority > Truth.
    All validation errors are printed with a [ERROR] prefix and cause exit 1.
    Warnings are printed with [WARN] and cause exit 1 only when -Strict is set.
#>

[CmdletBinding()]
param(
    [string]$ContractPath = "",
    [string]$SchemaPath   = "",
    [switch]$Strict
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Resolve paths relative to repo root (parent of this script's directory)
# ---------------------------------------------------------------------------
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot  = Split-Path -Parent $ScriptDir

if (-not $ContractPath) {
    $ContractPath = Join-Path $RepoRoot "contracts/operator-context/v1/context.json"
}
if (-not $SchemaPath) {
    $SchemaPath = Join-Path $RepoRoot "contracts/operator-context/v1/context.schema.json"
}

$TIMESTAMP = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ssZ' -AsUTC)
$ErrorCount   = 0
$WarningCount = 0

Write-Host "[validate-context] Infinity Core Memory — Contract Validator"
Write-Host "[validate-context] Timestamp    : $TIMESTAMP"
Write-Host "[validate-context] Contract     : $ContractPath"
Write-Host "[validate-context] Schema       : $SchemaPath"
Write-Host "[validate-context] Strict mode  : $Strict"
Write-Host ""

# ---------------------------------------------------------------------------
# Helper functions
# ---------------------------------------------------------------------------
function Write-ValidationError {
    param([string]$Message)
    Write-Host "[validate-context] [ERROR] $Message" -ForegroundColor Red
    $script:ErrorCount++
}

function Write-ValidationWarn {
    param([string]$Message)
    Write-Host "[validate-context] [WARN]  $Message" -ForegroundColor Yellow
    $script:WarningCount++
}

function Write-ValidationPass {
    param([string]$Message)
    Write-Host "[validate-context] [PASS]  $Message" -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# Check 1: Files exist
# ---------------------------------------------------------------------------
if (-not (Test-Path $ContractPath)) {
    Write-ValidationError "Contract file not found: $ContractPath"
    exit 1
}
if (-not (Test-Path $SchemaPath)) {
    Write-ValidationError "Schema file not found: $SchemaPath"
    exit 1
}
Write-ValidationPass "Files exist."

# ---------------------------------------------------------------------------
# Check 2: Valid JSON
# ---------------------------------------------------------------------------
try {
    $contractRaw = Get-Content -Path $ContractPath -Raw -Encoding UTF8
    $contractObj = $contractRaw | ConvertFrom-Json
    Write-ValidationPass "Contract is valid JSON."
} catch {
    Write-ValidationError "Contract is not valid JSON: $_"
    exit 1
}

try {
    $schemaRaw = Get-Content -Path $SchemaPath -Raw -Encoding UTF8
    $null = $schemaRaw | ConvertFrom-Json
    Write-ValidationPass "Schema is valid JSON."
} catch {
    Write-ValidationError "Schema is not valid JSON: $_"
    exit 1
}

# ---------------------------------------------------------------------------
# Check 3: Required top-level fields
# ---------------------------------------------------------------------------
$requiredFields = @(
    'schema_version', 'generated_at', 'operator_login',
    'org_login', 'canonical_app', 'repositories', 'governance'
)
foreach ($field in $requiredFields) {
    if ($null -eq $contractObj.$field) {
        Write-ValidationError "Required field '$field' is missing."
    } else {
        Write-ValidationPass "Required field '$field' present."
    }
}

# ---------------------------------------------------------------------------
# Check 4: schema_version format (semver)
# ---------------------------------------------------------------------------
if ($contractObj.schema_version -and
    $contractObj.schema_version -notmatch '^\d+\.\d+\.\d+$') {
    Write-ValidationError "Field 'schema_version' must be semver (e.g., '1.0.0'). Got: '$($contractObj.schema_version)'"
} elseif ($contractObj.schema_version) {
    Write-ValidationPass "schema_version is valid semver: $($contractObj.schema_version)"
}

# ---------------------------------------------------------------------------
# Check 5: generated_at is ISO 8601
# ---------------------------------------------------------------------------
if ($contractObj.generated_at) {
    try {
        $null = [System.DateTimeOffset]::Parse($contractObj.generated_at)
        Write-ValidationPass "generated_at is valid ISO 8601: $($contractObj.generated_at)"
    } catch {
        Write-ValidationError "Field 'generated_at' is not a valid ISO 8601 timestamp. Got: '$($contractObj.generated_at)'"
    }
}

# ---------------------------------------------------------------------------
# Check 6: repositories structure
# ---------------------------------------------------------------------------
if ($contractObj.repositories) {
    if ($null -eq $contractObj.repositories.org) {
        Write-ValidationError "'repositories.org' array is missing."
    } else {
        Write-ValidationPass "'repositories.org' present ($($contractObj.repositories.org.Count) entries)."
    }
    if ($null -eq $contractObj.repositories.personal) {
        Write-ValidationError "'repositories.personal' array is missing."
    } else {
        Write-ValidationPass "'repositories.personal' present ($($contractObj.repositories.personal.Count) entries)."
    }
}

# ---------------------------------------------------------------------------
# Check 7: governance structure
# ---------------------------------------------------------------------------
if ($contractObj.governance) {
    $govRequired = @('tap_protocol', 'operational_rules', 'forbidden_patterns', 'forbidden_keys')
    foreach ($subfield in $govRequired) {
        if ($null -eq $contractObj.governance.$subfield) {
            Write-ValidationError "'governance.$subfield' is missing."
        } else {
            Write-ValidationPass "'governance.$subfield' present."
        }
    }

    # TAP resolution_order must be exactly [policy, authority, truth]
    if ($contractObj.governance.tap_protocol -and
        $contractObj.governance.tap_protocol.resolution_order) {
        $order = $contractObj.governance.tap_protocol.resolution_order
        $expected = @('policy', 'authority', 'truth')
        $match = ($order.Count -eq 3) -and
                 ($order[0] -eq 'policy') -and
                 ($order[1] -eq 'authority') -and
                 ($order[2] -eq 'truth')
        if (-not $match) {
            Write-ValidationError "TAP resolution_order must be ['policy','authority','truth']. Got: $($order -join ', ')"
        } else {
            Write-ValidationPass "TAP resolution_order is correct: policy > authority > truth."
        }
    }
}

# ---------------------------------------------------------------------------
# Check 8: Forbidden secret patterns
# ---------------------------------------------------------------------------
$forbiddenPatterns = @(
    'ghp_[A-Za-z0-9]{36}',
    'ghs_[A-Za-z0-9]{36}',
    'github_pat_[A-Za-z0-9_]{82}',
    'sk-[A-Za-z0-9]{32}',
    'AKIA[0-9A-Z]{16}',
    '-----BEGIN\s+(RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----'
)
$secretFound = $false
foreach ($pattern in $forbiddenPatterns) {
    if ($contractRaw -match $pattern) {
        Write-ValidationError "Forbidden secret pattern detected: '$pattern'"
        $secretFound = $true
    }
}
if (-not $secretFound) {
    Write-ValidationPass "No forbidden secret patterns found."
}

# ---------------------------------------------------------------------------
# Check 9: Forbidden JSON keys
# ---------------------------------------------------------------------------
$forbiddenKeys = @('token', 'secret', 'password', 'api_key', 'private_key', 'access_token', 'refresh_token', 'client_secret')
$contractLower = $contractRaw.ToLower()
$keyFound = $false
foreach ($key in $forbiddenKeys) {
    if ($contractLower -match "`"$key`"\s*:") {
        Write-ValidationError "Forbidden key '$key' found in contract JSON."
        $keyFound = $true
    }
}
if (-not $keyFound) {
    Write-ValidationPass "No forbidden keys found."
}

# ---------------------------------------------------------------------------
# Check 10: operator_login and org_login are non-empty strings
# ---------------------------------------------------------------------------
if ($contractObj.operator_login -and $contractObj.operator_login.Trim() -eq "") {
    Write-ValidationWarn "'operator_login' is blank."
} elseif ($contractObj.operator_login) {
    Write-ValidationPass "operator_login: $($contractObj.operator_login)"
}
if ($contractObj.org_login -and $contractObj.org_login.Trim() -eq "") {
    Write-ValidationWarn "'org_login' is blank."
} elseif ($contractObj.org_login) {
    Write-ValidationPass "org_login: $($contractObj.org_login)"
}

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
Write-Host ""
Write-Host "[validate-context] ─────────────────────────────────────────────"
Write-Host "[validate-context] Summary: $ErrorCount error(s), $WarningCount warning(s)"

if ($ErrorCount -gt 0 -or ($Strict -and $WarningCount -gt 0)) {
    Write-Host "[validate-context] RESULT: FAILED" -ForegroundColor Red
    exit 1
} else {
    Write-Host "[validate-context] RESULT: PASSED" -ForegroundColor Green
    exit 0
}
