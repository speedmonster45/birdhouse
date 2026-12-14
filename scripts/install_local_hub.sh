#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# AvianLens S3 — Turnkey Local Home-Wi-Fi Hub Installer (Raspberry Pi / Linux)
# Supports direct pipe install from your Render portal:
#   curl -fsSL https://avianlens-prod.onrender.com/install.sh | sudo bash
# ============================================================================

if [ "${EUID:-$(id -u)}" -ne 0 ]; then
  echo "Please run with sudo: curl -fsSL https://avianlens-prod.onrender.com/install.sh | sudo bash"
  exit 1
fi

APP_USER="${SUDO_USER:-pi}"
if ! id "$APP_USER" >/dev/null 2>&1; then APP_USER="root"; fi
REPO_URL="https://github.com/speedmonster45/birdhouse.git"
INSTALL_DIR="/opt/avianlens"
BACKEND_DIR="$INSTALL_DIR/backend"

echo "[1/6] Installing system packages + Avahi mDNS (http://avianlens.local:8000)..."
apt-get update -qq
apt-get install -y -qq git avahi-daemon python3-venv python3-pip curl

echo "[2/6] Configuring local mDNS hostname 'avianlens.local'..."
hostnamectl set-hostname avianlens || echo "avianlens" > /etc/hostname
if ! grep -q "127.0.1.1.*avianlens" /etc/hosts; then
  echo "127.0.1.1 avianlens" >> /etc/hosts
fi
systemctl enable --now avahi-daemon

echo "[3/6] Fetching latest production AvianLens release (main branch)..."
if [ -d "$INSTALL_DIR/.git" ]; then
  git -C "$INSTALL_DIR" fetch origin main
  git -C "$INSTALL_DIR" checkout main
  git -C "$INSTALL_DIR" pull --ff-only origin main
else
  git clone --branch main --single-branch "$REPO_URL" "$INSTALL_DIR"
fi
chown -R "$APP_USER":"$APP_USER" "$INSTALL_DIR"

echo "[4/6] Setting up lightweight Python venv & Google AIY Birds V1 LiteRT (~150 MB)..."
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

echo "[5/6] Installing auto-starting systemd service + nightly 3 AM OTA firmware sync..."
cat >/etc/systemd/system/avianlens.service <<EOF
[Unit]
Description=AvianLens S3 Local Home-Wi-Fi Bird Feeder Hub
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

cat >/etc/systemd/system/avianlens-ota-sync.service <<EOF
[Unit]
Description=AvianLens S3 Nightly GitHub OTA Firmware Cache Sync
After=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/bin/curl -fsS -X POST http://127.0.0.1:8000/api/v1/admin/sync-ota -H "X-Api-Key: dev-feeder-key"
EOF

cat >/etc/systemd/system/avianlens-ota-sync.timer <<EOF
[Unit]
Description=Run AvianLens OTA Firmware Sync nightly at 3:15 AM

[Timer]
OnCalendar=*-*-* 03:15:00
RandomizedDelaySec=1800
Persistent=true

[Install]
WantedBy=timers.target
EOF

echo "[6/6] Starting AvianLens Hub & Nightly OTA Sync Timer..."
systemctl daemon-reload
systemctl enable --now avianlens.service avianlens-ota-sync.timer

echo ""
echo "=================================================================="
echo " AvianLens S3 Local Hub is LIVE!"
echo " 1. Open on any device on this Wi-Fi: http://avianlens.local:8000"
echo " 2. Point your ESP32-S3 feeder API URL to: http://avianlens.local:8000"
echo " 3. Nightly OTA firmware sync is enabled automatically."
echo "=================================================================="
