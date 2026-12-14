#!/usr/bin/env bash
set -euo pipefail
# Launches isolated PRODUCTION server on port 8000 (clean UI, no dev banner, data/prod)
cd "$(dirname "$0")/../backend"
export APP_ENV=prod
export DATA_DIR=./data/prod
export MIN_BIRD_CONFIDENCE=0.85
export AB_ENABLED=true
exec .venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000
