#!/usr/bin/env bash
# ==============================================================================
# Infinity Core Memory — Cloud Sync Script
# ==============================================================================
# Syncs memory snapshot artifacts to configured cloud storage providers.
# Supports: AWS S3, Google Cloud Storage (GCS), Azure Blob Storage.
#
# Configuration: Add `cloud_sync` section to .infinity/memory/snapshot-config.json
# See: .infinity/memory/snapshot-config.json for the config schema.
#
# Usage:
#   bash scripts/cloud-sync.sh [--provider <aws|gcp|azure|all>] [--dry-run] [--verbose]
#
# Flags:
#   --provider <name>  Sync to a specific provider (default: all configured)
#   --dry-run          Show what would be synced without executing
#   --verbose          Verbose output
#   --download         Download latest from cloud to local (pull mode)
#
# Files synced:
#   .infinity/ACTIVE_MEMORY.md
#   .infinity/memory/snapshots/latest.json
#   .infinity/memory/snapshots/latest.md
#
# Requirements (only the provider you configure):
#   AWS S3:  aws-cli v2 configured with appropriate credentials
#   GCS:     gcloud CLI configured with appropriate credentials
#   Azure:   az-cli configured with appropriate credentials
#
# SECURITY: No credentials are stored in this script or any memory artifact.
# All credentials must be in your local CLI credential store or environment.
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
CONFIG_FILE="${REPO_ROOT}/.infinity/memory/snapshot-config.json"

SYNC_FILES=(
    ".infinity/ACTIVE_MEMORY.md"
    ".infinity/memory/snapshots/latest.json"
    ".infinity/memory/snapshots/latest.md"
)

PROVIDER_FILTER="all"
DRY_RUN=false
VERBOSE=false
DOWNLOAD=false

for arg in "$@"; do
    case "$arg" in
        --provider) PROVIDER_FILTER="${2:-all}"; shift ;;
        --dry-run)  DRY_RUN=true ;;
        --verbose)  VERBOSE=true ;;
        --download) DOWNLOAD=true ;;
        --help|-h)
            sed -n '2,22p' "$0" | sed 's/^# //'
            exit 0
            ;;
        *) ;;
    esac
done

log() { echo "[cloud-sync] $1"; }
logv() { [[ "${VERBOSE}" == "true" ]] && echo "[cloud-sync] $1" >&2 || true; }
dry() { [[ "${DRY_RUN}" == "true" ]] && echo "[cloud-sync] DRY-RUN: $*" || "$@"; }

log "Infinity Core Memory — Cloud Sync"
log "Timestamp: $(date -u +"%Y-%m-%dT%H:%M:%SZ")"
log "Mode: $([ "${DOWNLOAD}" == "true" ] && echo "DOWNLOAD (cloud → local)" || echo "UPLOAD (local → cloud)")"
[[ "${DRY_RUN}" == "true" ]] && log "DRY-RUN mode: no changes will be made."

# --------------------------------------------------------------------------
# Load cloud sync config from snapshot-config.json
# --------------------------------------------------------------------------
if [[ ! -f "${CONFIG_FILE}" ]]; then
    log "ERROR: snapshot-config.json not found at ${CONFIG_FILE}"
    exit 1
fi

CLOUD_CONFIG=$(python3 -c "
import json, sys
with open('${CONFIG_FILE}') as f:
    config = json.load(f)
cloud = config.get('cloud_sync', {})
if not cloud:
    print('NONE')
else:
    print(json.dumps(cloud))
" 2>/dev/null || echo "NONE")

if [[ "${CLOUD_CONFIG}" == "NONE" ]] || [[ -z "${CLOUD_CONFIG}" ]]; then
    log ""
    log "No cloud_sync configuration found in snapshot-config.json."
    log ""
    log "To enable cloud sync, add a 'cloud_sync' section to .infinity/memory/snapshot-config.json:"
    log ""
    log '  "cloud_sync": {'
    log '    "aws_s3": {'
    log '      "enabled": true,'
    log '      "bucket": "your-bucket-name",'
    log '      "prefix": "infinity-memory/",'
    log '      "region": "us-east-1"'
    log '    },'
    log '    "gcs": {'
    log '      "enabled": false,'
    log '      "bucket": "your-gcs-bucket",'
    log '      "prefix": "infinity-memory/"'
    log '    },'
    log '    "azure_blob": {'
    log '      "enabled": false,'
    log '      "storage_account": "youraccount",'
    log '      "container": "infinity-memory",'
    log '      "prefix": ""'
    log '    }'
    log '  }'
    log ""
    log "See .infinity/memory/policies/copilot-runtime.md for full documentation."
    exit 0
fi

# --------------------------------------------------------------------------
# AWS S3 Sync
# --------------------------------------------------------------------------
sync_aws_s3() {
    local config bucket prefix region
    config=$(python3 -c "
import json, sys
c = json.loads('${CLOUD_CONFIG}')
s3 = c.get('aws_s3', {})
if not s3.get('enabled', False):
    sys.exit(1)
print(s3.get('bucket',''))
print(s3.get('prefix',''))
print(s3.get('region','us-east-1'))
" 2>/dev/null) || { logv "AWS S3 not enabled or not configured."; return 0; }

    bucket=$(echo "${config}" | sed -n '1p')
    prefix=$(echo "${config}" | sed -n '2p')
    region=$(echo "${config}" | sed -n '3p')

    if [[ -z "${bucket}" ]]; then
        log "WARNING: AWS S3 enabled but bucket not set."
        return 1
    fi

    if ! command -v aws &>/dev/null; then
        log "WARNING: aws-cli not found. Install with: pip install awscli"
        return 1
    fi

    log "Syncing to AWS S3: s3://${bucket}/${prefix}"

    for file in "${SYNC_FILES[@]}"; do
        local src="${REPO_ROOT}/${file}"
        local dest="s3://${bucket}/${prefix}${file}"
        if [[ ! -f "${src}" ]]; then
            logv "Skipping missing file: ${src}"
            continue
        fi
        if [[ "${DOWNLOAD}" == "true" ]]; then
            logv "DOWNLOAD: ${dest} → ${src}"
            dry aws s3 cp "${dest}" "${src}" --region "${region}"
        else
            logv "UPLOAD: ${src} → ${dest}"
            dry aws s3 cp "${src}" "${dest}" --region "${region}" \
                --metadata "generated-by=infinity-core-memory"
        fi
    done
    log "✓ AWS S3 sync complete."
}

# --------------------------------------------------------------------------
# Google Cloud Storage Sync
# --------------------------------------------------------------------------
sync_gcs() {
    local config bucket prefix
    config=$(python3 -c "
import json, sys
c = json.loads('${CLOUD_CONFIG}')
gcs = c.get('gcs', {})
if not gcs.get('enabled', False):
    sys.exit(1)
print(gcs.get('bucket',''))
print(gcs.get('prefix',''))
" 2>/dev/null) || { logv "GCS not enabled or not configured."; return 0; }

    bucket=$(echo "${config}" | sed -n '1p')
    prefix=$(echo "${config}" | sed -n '2p')

    if [[ -z "${bucket}" ]]; then
        log "WARNING: GCS enabled but bucket not set."
        return 1
    fi

    if ! command -v gsutil &>/dev/null && ! command -v gcloud &>/dev/null; then
        log "WARNING: gsutil/gcloud not found. Install Google Cloud SDK."
        return 1
    fi

    local gstool="gsutil"
    command -v gsutil &>/dev/null || gstool="gcloud storage"

    log "Syncing to GCS: gs://${bucket}/${prefix}"

    for file in "${SYNC_FILES[@]}"; do
        local src="${REPO_ROOT}/${file}"
        local dest="gs://${bucket}/${prefix}${file}"
        if [[ ! -f "${src}" ]]; then
            logv "Skipping missing file: ${src}"
            continue
        fi
        if [[ "${DOWNLOAD}" == "true" ]]; then
            logv "DOWNLOAD: ${dest} → ${src}"
            dry ${gstool} cp "${dest}" "${src}"
        else
            logv "UPLOAD: ${src} → ${dest}"
            dry ${gstool} cp "${src}" "${dest}"
        fi
    done
    log "✓ GCS sync complete."
}

# --------------------------------------------------------------------------
# Azure Blob Storage Sync
# --------------------------------------------------------------------------
sync_azure() {
    local config storage_account container prefix
    config=$(python3 -c "
import json, sys
c = json.loads('${CLOUD_CONFIG}')
az = c.get('azure_blob', {})
if not az.get('enabled', False):
    sys.exit(1)
print(az.get('storage_account',''))
print(az.get('container','infinity-memory'))
print(az.get('prefix',''))
" 2>/dev/null) || { logv "Azure Blob not enabled or not configured."; return 0; }

    storage_account=$(echo "${config}" | sed -n '1p')
    container=$(echo "${config}" | sed -n '2p')
    prefix=$(echo "${config}" | sed -n '3p')

    if [[ -z "${storage_account}" ]]; then
        log "WARNING: Azure Blob enabled but storage_account not set."
        return 1
    fi

    if ! command -v az &>/dev/null; then
        log "WARNING: az-cli not found. Install with: pip install azure-cli"
        return 1
    fi

    log "Syncing to Azure Blob: ${storage_account}/${container}/${prefix}"

    for file in "${SYNC_FILES[@]}"; do
        local src="${REPO_ROOT}/${file}"
        local blob_name="${prefix}${file}"
        if [[ ! -f "${src}" ]]; then
            logv "Skipping missing file: ${src}"
            continue
        fi
        if [[ "${DOWNLOAD}" == "true" ]]; then
            logv "DOWNLOAD: ${blob_name} → ${src}"
            dry az storage blob download \
                --account-name "${storage_account}" \
                --container-name "${container}" \
                --name "${blob_name}" \
                --file "${src}" \
                --overwrite
        else
            logv "UPLOAD: ${src} → ${blob_name}"
            dry az storage blob upload \
                --account-name "${storage_account}" \
                --container-name "${container}" \
                --name "${blob_name}" \
                --file "${src}" \
                --overwrite
        fi
    done
    log "✓ Azure Blob sync complete."
}

# --------------------------------------------------------------------------
# Execute based on provider filter
# --------------------------------------------------------------------------
SYNCED=false

if [[ "${PROVIDER_FILTER}" == "all" ]] || [[ "${PROVIDER_FILTER}" == "aws" ]]; then
    sync_aws_s3 && SYNCED=true || true
fi
if [[ "${PROVIDER_FILTER}" == "all" ]] || [[ "${PROVIDER_FILTER}" == "gcp" ]]; then
    sync_gcs && SYNCED=true || true
fi
if [[ "${PROVIDER_FILTER}" == "all" ]] || [[ "${PROVIDER_FILTER}" == "azure" ]]; then
    sync_azure && SYNCED=true || true
fi

if [[ "${SYNCED}" == "false" ]]; then
    log "No providers were synced (none enabled or no matching provider filter)."
fi

log "Cloud sync complete."
