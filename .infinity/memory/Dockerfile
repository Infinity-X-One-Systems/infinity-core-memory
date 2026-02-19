# Infinity Core Memory — Snapshot Generator Dockerfile
# =====================================================
# Builds a minimal, reproducible environment for running
# the snapshot builder. No secrets are baked in.
#
# Usage (standalone):
#   docker build -t infinity-memory-generator .
#   docker run --rm -v $(pwd):/workspace infinity-memory-generator
#
# Usage (via compose):
#   docker compose -f .infinity/memory/docker-compose.yml up --build
#
# To print rehydration bundle only:
#   docker run --rm -v $(pwd):/workspace infinity-memory-generator --print --dry-run

FROM python:3.12-slim

LABEL org.opencontainers.image.title="Infinity Core Memory Generator" \
      org.opencontainers.image.description="Generates deterministic, redacted memory snapshots for AI agents." \
      org.opencontainers.image.source="https://github.com/Infinity-X-One-Systems/infinity-core-memory" \
      org.opencontainers.image.version="1.0.0" \
      org.opencontainers.image.licenses="MIT"

# Security: run as non-root
RUN groupadd -r memgen && useradd -r -g memgen -d /app memgen

WORKDIR /workspace

# Install Python dependencies from requirements file
COPY scripts/requirements.txt /tmp/requirements.txt
RUN pip install --no-cache-dir -r /tmp/requirements.txt

# Copy entrypoint
COPY .infinity/memory/entrypoint.sh /app/entrypoint.sh
RUN chmod +x /app/entrypoint.sh

# Copy snapshot builder
COPY scripts/snapshot_builder.py /app/snapshot_builder.py

# Default: /workspace is mounted from host
# Entrypoint delegates to snapshot_builder.py with host workspace
USER memgen

ENTRYPOINT ["/app/entrypoint.sh"]
CMD []
