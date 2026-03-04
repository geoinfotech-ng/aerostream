#!/usr/bin/env bash
###############################################
# AeroStream – VM Startup Script
#
# Runs automatically on first boot via GCE
# metadata_startup_script.  Terraform injects
# the repo_url and repo_branch variables.
###############################################
set -euo pipefail

REPO_URL="${repo_url}"
REPO_BRANCH="${repo_branch}"
INSTALL_DIR="/opt/aerostream"
LOG="/var/log/aerostream-startup.log"

exec > >(tee -a "$LOG") 2>&1
echo "========================================="
echo "  AeroStream startup — $(date -u +%FT%TZ)"
echo "========================================="

# ── 1. System updates ───────────────────────────────────────
echo "[1/6] Updating packages…"
apt-get update -qq
apt-get upgrade -y -qq

# ── 2. Install Docker ───────────────────────────────────────
echo "[2/6] Installing Docker…"
if ! command -v docker &>/dev/null; then
  apt-get install -y -qq \
    ca-certificates \
    curl \
    gnupg \
    lsb-release

  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
  chmod a+r /etc/apt/keyrings/docker.gpg

  echo \
    "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
    https://download.docker.com/linux/ubuntu \
    $(lsb_release -cs) stable" \
    > /etc/apt/sources.list.d/docker.list

  apt-get update -qq
  apt-get install -y -qq \
    docker-ce \
    docker-ce-cli \
    containerd.io \
    docker-buildx-plugin \
    docker-compose-plugin

  systemctl enable --now docker
  echo "  Docker installed: $(docker --version)"
else
  echo "  Docker already present: $(docker --version)"
fi

# ── 3. Install Docker Compose (standalone, fallback) ────────
echo "[3/6] Verifying Docker Compose…"
if docker compose version &>/dev/null; then
  echo "  Docker Compose plugin available: $(docker compose version)"
else
  echo "  Installing standalone docker-compose…"
  COMPOSE_VERSION="2.29.2"
  curl -fsSL "https://github.com/docker/compose/releases/download/v${COMPOSE_VERSION}/docker-compose-$(uname -s)-$(uname -m)" \
    -o /usr/local/bin/docker-compose
  chmod +x /usr/local/bin/docker-compose
  echo "  docker-compose installed: $(/usr/local/bin/docker-compose --version)"
fi

# ── 4. Clone repository ────────────────────────────────────
echo "[4/6] Cloning repository…"
apt-get install -y -qq git

if [ -d "$INSTALL_DIR" ]; then
  echo "  Directory exists — pulling latest…"
  cd "$INSTALL_DIR"
  git fetch --all
  git checkout "$REPO_BRANCH"
  git pull origin "$REPO_BRANCH"
else
  git clone --branch "$REPO_BRANCH" "$REPO_URL" "$INSTALL_DIR"
  cd "$INSTALL_DIR"
fi

# ── 5. Write docker-compose.yml ─────────────────────────────
echo "[5/6] Writing docker-compose.yml…"

# Discover the VM's external IP from the GCE metadata server.
VM_IP=$(curl -sf -H "Metadata-Flavor: Google" \
  http://metadata.google.internal/computeMetadata/v1/instance/network-interfaces/0/access-configs/0/external-ip)

cat > "$INSTALL_DIR/docker-compose.yml" <<COMPOSE
version: "3.9"

services:
  # ── Streaming server (MediaMTX) ────────────────────────────
  streaming-server:
    build: ./streaming-server
    container_name: aerostream-streaming
    network_mode: host
    restart: unless-stopped
    labels:
      app: aerostream
      component: streaming

  # ── Backend API (FastAPI) ──────────────────────────────────
  backend:
    build: ./backend
    container_name: aerostream-backend
    network_mode: host
    restart: unless-stopped
    environment:
      - VM_IP=$VM_IP
      - HOST=0.0.0.0
      - PORT=8000
      - LOG_LEVEL=INFO
      - RTMP_PORT=1935
      - RTSP_PORT=8554
      - WEBRTC_PORT=8889
    labels:
      app: aerostream
      component: backend
COMPOSE

echo "  docker-compose.yml written with VM_IP=$VM_IP"

# ── 6. Build and start containers ───────────────────────────
echo "[6/6] Starting containers…"
cd "$INSTALL_DIR"
docker compose up -d --build

echo "========================================="
echo "  AeroStream startup complete"
echo "  VM IP  : $VM_IP"
echo "  API    : http://$VM_IP:8000/health"
echo "  RTMP   : rtmp://$VM_IP/live/{key}"
echo "  RTSP   : rtsp://$VM_IP:8554/live/{key}"
echo "  WebRTC : http://$VM_IP:8889/live/{key}"
echo "========================================="
