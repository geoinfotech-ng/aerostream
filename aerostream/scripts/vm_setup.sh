#!/usr/bin/env bash
###############################################
# AeroStream – VM Setup
#
# SSHs into the Compute Engine VM and:
#   1. Installs Docker + Docker Compose
#   2. Installs Git
#   3. Clones the AeroStream repository
#   4. Writes docker-compose.yml with the VM IP
#   5. Starts all services
#
# Usage:
#   ./vm_setup.sh <VM_IP>
#   ./vm_setup.sh 34.120.88.21
#
# Environment variables:
#   GCP_PROJECT   (default: dominos-485213)
#   GCP_ZONE      (default: us-central1-a)
#   VM_NAME       (default: aerostream-server)
#   SSH_USER      (default: ubuntu)
#   REPO_URL      (default: https://github.com/your-org/aerostream.git)
#   REPO_BRANCH   (default: main)
###############################################
set -euo pipefail

# ── Defaults ─────────────────────────────────────────────────
GCP_PROJECT="${GCP_PROJECT:-dominos-485213}"
GCP_ZONE="${GCP_ZONE:-us-central1-a}"
VM_NAME="${VM_NAME:-aerostream-server}"
SSH_USER="${SSH_USER:-ubuntu}"
REPO_URL="${REPO_URL:-https://github.com/your-org/aerostream.git}"
REPO_BRANCH="${REPO_BRANCH:-main}"
INSTALL_DIR="/opt/aerostream"

# ── Colours ──────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

log()   { echo -e "${CYAN}[vm_setup]${NC} $*"; }
ok()    { echo -e "${GREEN}[vm_setup]${NC} $*"; }
warn()  { echo -e "${YELLOW}[vm_setup]${NC} $*"; }
err()   { echo -e "${RED}[vm_setup]${NC} $*" >&2; }
step()  { echo -e "\n${BOLD}${CYAN}━━━ $* ━━━${NC}"; }

# ── Input validation ─────────────────────────────────────────
VM_IP="${1:-}"
if [[ -z "$VM_IP" ]]; then
  err "Usage: $0 <VM_IP>"
  err "  Example: $0 34.120.88.21"
  exit 1
fi

log "Target VM: ${VM_IP}"
log "Project:   ${GCP_PROJECT}"
log "Zone:      ${GCP_ZONE}"

# ── Helper: run a command on the remote VM via gcloud SSH ────
remote_exec() {
  gcloud compute ssh "${SSH_USER}@${VM_NAME}" \
    --project="$GCP_PROJECT" \
    --zone="$GCP_ZONE" \
    --command="$1" \
    --quiet \
    -- -o StrictHostKeyChecking=no -o ConnectTimeout=30
}

# ── Wait for SSH to become available ─────────────────────────
step "Step 1/6 — Waiting for SSH"

MAX_RETRIES=20
RETRY_DELAY=15
for i in $(seq 1 $MAX_RETRIES); do
  if remote_exec "echo 'SSH ready'" &>/dev/null; then
    ok "SSH connection established"
    break
  fi
  if [[ $i -eq $MAX_RETRIES ]]; then
    err "SSH not available after $((MAX_RETRIES * RETRY_DELAY))s — aborting"
    exit 1
  fi
  warn "Attempt $i/$MAX_RETRIES — retrying in ${RETRY_DELAY}s…"
  sleep "$RETRY_DELAY"
done

# ── Install Docker ───────────────────────────────────────────
step "Step 2/6 — Installing Docker"

remote_exec "
set -e

if command -v docker &>/dev/null; then
  echo '[vm] Docker already installed: \$(docker --version)'
else
  echo '[vm] Installing Docker…'
  sudo apt-get update -qq
  sudo apt-get install -y -qq ca-certificates curl gnupg lsb-release

  sudo install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
  sudo chmod a+r /etc/apt/keyrings/docker.gpg

  echo \"deb [arch=\$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
    https://download.docker.com/linux/ubuntu \
    \$(lsb_release -cs) stable\" \
    | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

  sudo apt-get update -qq
  sudo apt-get install -y -qq \
    docker-ce \
    docker-ce-cli \
    containerd.io \
    docker-buildx-plugin \
    docker-compose-plugin

  sudo systemctl enable --now docker
  sudo usermod -aG docker \$USER
  echo '[vm] Docker installed: \$(docker --version)'
fi
"
ok "Docker installation complete"

# ── Verify Docker Compose ────────────────────────────────────
step "Step 3/6 — Verifying Docker Compose"

remote_exec "
set -e
if sudo docker compose version &>/dev/null; then
  echo \"[vm] Docker Compose available: \$(sudo docker compose version)\"
else
  echo '[vm] Installing standalone docker-compose…'
  COMPOSE_VERSION='2.29.2'
  sudo curl -fsSL \"https://github.com/docker/compose/releases/download/v\${COMPOSE_VERSION}/docker-compose-\$(uname -s)-\$(uname -m)\" \
    -o /usr/local/bin/docker-compose
  sudo chmod +x /usr/local/bin/docker-compose
  echo \"[vm] docker-compose installed: \$(/usr/local/bin/docker-compose --version)\"
fi
"
ok "Docker Compose verified"

# ── Clone the repository ────────────────────────────────────
step "Step 4/6 — Cloning repository"

remote_exec "
set -e
sudo apt-get install -y -qq git

if [ -d '${INSTALL_DIR}' ]; then
  echo '[vm] Repository already exists — pulling latest…'
  cd '${INSTALL_DIR}'
  sudo git fetch --all
  sudo git checkout '${REPO_BRANCH}'
  sudo git pull origin '${REPO_BRANCH}'
else
  echo '[vm] Cloning ${REPO_URL} (branch: ${REPO_BRANCH})…'
  sudo git clone --branch '${REPO_BRANCH}' '${REPO_URL}' '${INSTALL_DIR}'
fi

echo '[vm] Repository ready at ${INSTALL_DIR}'
ls -la '${INSTALL_DIR}'
"
ok "Repository cloned to ${INSTALL_DIR}"

# ── Write docker-compose.yml ─────────────────────────────────
step "Step 5/6 — Generating docker-compose.yml"

remote_exec "
set -e

# Detect external IP from GCE metadata (more reliable than passed arg)
DETECTED_IP=\$(curl -sf -H 'Metadata-Flavor: Google' \
  http://metadata.google.internal/computeMetadata/v1/instance/network-interfaces/0/access-configs/0/external-ip \
  || echo '${VM_IP}')

echo \"[vm] Using VM_IP=\${DETECTED_IP}\"

sudo tee '${INSTALL_DIR}/docker-compose.yml' > /dev/null <<COMPOSE
version: \"3.9\"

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
      - VM_IP=\${DETECTED_IP}
      - HOST=0.0.0.0
      - PORT=8000
      - LOG_LEVEL=INFO
      - RTMP_PORT=1935
      - RTSP_PORT=8554
      - WEBRTC_PORT=8889
    labels:
      app: aerostream
      component: backend

  # ── Prometheus ─────────────────────────────────────────────
  prometheus:
    image: prom/prometheus:v2.53.0
    container_name: aerostream-prometheus
    restart: unless-stopped
    command:
      - \"--config.file=/etc/prometheus/prometheus.yml\"
      - \"--storage.tsdb.path=/prometheus\"
      - \"--storage.tsdb.retention.time=15d\"
      - \"--web.enable-lifecycle\"
    volumes:
      - ./monitoring/prometheus/prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prometheus_data:/prometheus
    ports:
      - \"9090:9090\"
    extra_hosts:
      - \"host.docker.internal:host-gateway\"
    labels:
      app: aerostream
      component: monitoring

  # ── Grafana ────────────────────────────────────────────────
  grafana:
    image: grafana/grafana:11.1.0
    container_name: aerostream-grafana
    restart: unless-stopped
    environment:
      - GF_SECURITY_ADMIN_USER=admin
      - GF_SECURITY_ADMIN_PASSWORD=admin
      - GF_USERS_ALLOW_SIGN_UP=false
      - GF_DASHBOARDS_DEFAULT_HOME_DASHBOARD_PATH=/var/lib/grafana/dashboards/aerostream-dashboard.json
    volumes:
      - ./monitoring/grafana/datasources.yml:/etc/grafana/provisioning/datasources/datasources.yml:ro
      - ./monitoring/grafana/dashboard.yml:/etc/grafana/provisioning/dashboards/dashboard.yml:ro
      - ./monitoring/grafana/aerostream-dashboard.json:/var/lib/grafana/dashboards/aerostream-dashboard.json:ro
      - grafana_data:/var/lib/grafana
    ports:
      - \"3000:3000\"
    depends_on:
      - prometheus
    labels:
      app: aerostream
      component: monitoring

  # ── Node Exporter ──────────────────────────────────────────
  node-exporter:
    image: prom/node-exporter:v1.8.1
    container_name: aerostream-node-exporter
    restart: unless-stopped
    command:
      - \"--path.procfs=/host/proc\"
      - \"--path.sysfs=/host/sys\"
      - \"--path.rootfs=/rootfs\"
      - \"--collector.filesystem.mount-points-exclude=^/(sys|proc|dev|host|etc)(\\\\$\\\\$|/)\"
    volumes:
      - /proc:/host/proc:ro
      - /sys:/host/sys:ro
      - /:/rootfs:ro
    ports:
      - \"9100:9100\"
    pid: host
    labels:
      app: aerostream
      component: monitoring

  # ── cAdvisor ───────────────────────────────────────────────
  cadvisor:
    image: gcr.io/cadvisor/cadvisor:v0.49.1
    container_name: aerostream-cadvisor
    restart: unless-stopped
    privileged: true
    volumes:
      - /:/rootfs:ro
      - /var/run:/var/run:ro
      - /sys:/sys:ro
      - /var/lib/docker/:/var/lib/docker:ro
      - /dev/disk/:/dev/disk:ro
    ports:
      - \"8080:8080\"
    devices:
      - /dev/kmsg
    labels:
      app: aerostream
      component: monitoring

volumes:
  prometheus_data:
    name: aerostream-prometheus-data
  grafana_data:
    name: aerostream-grafana-data
COMPOSE

echo '[vm] docker-compose.yml written'
"
ok "docker-compose.yml generated with VM_IP=${VM_IP}"

# ── Build and start containers ───────────────────────────────
step "Step 6/6 — Starting all services"

remote_exec "
set -e
cd '${INSTALL_DIR}'
sudo docker compose down --remove-orphans 2>/dev/null || true
sudo docker compose up -d --build
echo ''
echo '[vm] Running containers:'
sudo docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'
"
ok "All services started on ${VM_IP}"

echo ""
echo -e "${BOLD}${GREEN}════════════════════════════════════════════════${NC}"
echo -e "${BOLD}${GREEN}  VM setup complete${NC}"
echo -e "${GREEN}  VM IP       : ${VM_IP}${NC}"
echo -e "${GREEN}  API         : http://${VM_IP}:8000${NC}"
echo -e "${GREEN}  RTMP ingest : rtmp://${VM_IP}/live/{key}${NC}"
echo -e "${GREEN}  RTSP play   : rtsp://${VM_IP}:8554/live/{key}${NC}"
echo -e "${GREEN}  WebRTC play : http://${VM_IP}:8889/live/{key}${NC}"
echo -e "${GREEN}  Grafana     : http://${VM_IP}:3000${NC}"
echo -e "${GREEN}  Prometheus  : http://${VM_IP}:9090${NC}"
echo -e "${BOLD}${GREEN}════════════════════════════════════════════════${NC}"
