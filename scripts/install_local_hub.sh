#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# AvianLens S3 — One-Command Local Home-Wi-Fi Hub Installer (Raspberry Pi / Linux)
# Configures mDNS hostname "avianlens.local", lightweight Python venv + Google
# AIY Vision Birds V1 LiteRT (~150 MB), and an auto-starting systemd service.
#
# Usage on a fresh Raspberry Pi (connected to that home's Wi-Fi):
#   git clone https://github.com/speedmonster45/birdhouse.git ~/avianlens
#   cd ~/avianlens && sudo ./scripts/install_local_hub.sh
# ============================================================================

if [ "${EUID:-$(id -u)}" -ne 0 ]; then
  echo "Please run with sudo: sudo ./scripts/install_local_hub.sh"
  exit 1
fi

APP_USER="${SUDO_USER:-pi}"
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BACKEND_DIR="$REPO_DIR/backend"

echo "[1/5] Installing system packages + Avahi mDNS (for http://avianlens.local:8000)..."
apt-get update -qq
apt-get install -y -qq avahi-daemon python3-venv python3-pip curl

echo "[2/5] Setting local mDNS hostname to 'avianlens' (avianlens.local)..."
hostnamectl set-hostname avianlens || echo "avianlens" > /etc/hostname
if ! grep -q "127.0.1.1.*avianlens" /etc/hosts; then
  echo "127.0.1.1 avianlens" >> /etc/hosts
fi
systemctl enable --now avahi-daemon

echo "[3/5] Creating lightweight Python virtual environment & downloading Bird V1 model..."
sudo -u "$APP_USER" bash -c "
  cd '$BACKEND_DIR'
  python3 -m venv .venv
  .venv/bin/pip install --no-cache-dir --upgrade pip
  .venv/bin/pip install --no-cache-dir -r requirements.txt
  chmod +x download_models.sh && ./download_models.sh
  if [ ! -f .env ]; then
    cp .env.prod.example .env
    sed -i 's|PUBLIC_BASE_URL=.*|PUBLIC_BASE_URL=http://avianlens.local:8000|' .env
    sed -i 's|FEEDER_API_KEY=.*|FEEDER_API_KEY=dev-feeder-key|' .env
  fi
"

echo "[4/5] Installing auto-starting systemd service (avianlens.service)..."
cat >/etc/systemd/system/avianlens.service <<EOF
[Unit]
Description=AvianLens S3 Smart Bird Feeder Local Hub
After=network-online.target avahi-daemon.service
Wants=network-online.target

[Service]
Type=simple
User=${APP_USER}
WorkingDirectory=${BACKEND_DIR}
Environment=APP_ENV=prod
Environment=DATA_DIR=${BACKEND_DIR}/data/prod
Environment=MIN_BIRD_CONFIDENCE=0.85
Environment=AB_ENABLED=true
ExecStart=${BACKEND_DIR}/.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

echo "[5/5] Starting AvianLens local hub..."
systemctl daemon-reload
systemctl enable --now avianlens.service

echo ""
echo "=================================================================="
echo " AvianLens S3 Local Home Hub is LIVE!"
echo " Open on ANY phone/laptop on this Wi-Fi: http://avianlens.local:8000"
echo " Point this home's ESP32-S3 feeder API URL to: http://avianlens.local:8000"
echo "=================================================================="
