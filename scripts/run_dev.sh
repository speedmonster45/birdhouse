#!/usr/bin/env bash
set -euo pipefail
# Launches isolated DEV / STAGING server on port 8001 (live reload + Dev A/B Switcher, data/dev)
cd "$(dirname "$0")/../backend"
export APP_ENV=dev
export DATA_DIR=./data/dev
export MIN_BIRD_CONFIDENCE=0.85
export AB_ENABLED=true
exec .venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8001 --reload
