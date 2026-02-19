#!/usr/bin/env sh
# ==============================================================================
# Infinity Core Memory — Docker Entrypoint
# ==============================================================================
# Runs the snapshot builder inside the container.
# The host repo is mounted at /workspace via docker-compose.yml.
#
# All arguments passed to `docker run` or `docker compose run` are forwarded
# to snapshot_builder.py.
#
# Examples:
#   docker run --rm -v $(pwd):/workspace image          # full generation
#   docker run --rm -v $(pwd):/workspace image --print  # print bundle
#   docker run --rm -v $(pwd):/workspace image --dry-run
# ==============================================================================

set -eu

echo "[entrypoint] Infinity Core Memory Docker Generator"
echo "[entrypoint] Timestamp: $(date -u +"%Y-%m-%dT%H:%M:%SZ")"
echo "[entrypoint] Workspace: /workspace"

# The snapshot builder expects to run from REPO_ROOT.
# It resolves paths relative to itself, so we set cwd to /workspace
# and invoke it from there with an explicit path.
cd /workspace

exec python /app/snapshot_builder.py "$@"
