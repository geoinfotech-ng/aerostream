#!/usr/bin/env bash
###############################################
# AeroStream – Verify Services
#
# Checks that all AeroStream services are
# running and responsive after deployment.
#
# Usage:
#   ./verify_services.sh <VM_IP>
#   ./verify_services.sh 34.120.88.21
#
# Environment variables:
#   GCP_PROJECT   (default: dominos-485213)
#   GCP_ZONE      (default: us-central1-a)
#   VM_NAME       (default: aerostream-server)
#   SSH_USER      (default: ubuntu)
###############################################
set -euo pipefail

# ── Defaults ─────────────────────────────────────────────────
GCP_PROJECT="${GCP_PROJECT:-dominos-485213}"
GCP_ZONE="${GCP_ZONE:-us-central1-a}"
VM_NAME="${VM_NAME:-aerostream-server}"
SSH_USER="${SSH_USER:-ubuntu}"

# ── Colours ──────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

log()   { echo -e "${CYAN}[verify]${NC} $*"; }
ok()    { echo -e "${GREEN}  ✓${NC} $*"; }
fail()  { echo -e "${RED}  ✗${NC} $*"; }
warn()  { echo -e "${YELLOW}  ⚠${NC} $*"; }

# ── Input validation ─────────────────────────────────────────
VM_IP="${1:-}"
if [[ -z "$VM_IP" ]]; then
  echo -e "${RED}[verify]${NC} Usage: $0 <VM_IP>" >&2
  exit 1
fi

# ── Counters ─────────────────────────────────────────────────
TOTAL=0
PASSED=0
FAILED=0

check_result() {
  TOTAL=$((TOTAL + 1))
  if [[ "$1" -eq 0 ]]; then
    PASSED=$((PASSED + 1))
    ok "$2"
  else
    FAILED=$((FAILED + 1))
    fail "$2"
  fi
}

# ── Helper: run a command on the remote VM ───────────────────
remote_exec() {
  gcloud compute ssh "${SSH_USER}@${VM_NAME}" \
    --project="$GCP_PROJECT" \
    --zone="$GCP_ZONE" \
    --command="$1" \
    --quiet \
    -- -o StrictHostKeyChecking=no -o ConnectTimeout=15 2>/dev/null
}

echo ""
echo -e "${BOLD}${CYAN}══════════════════════════════════════════════════${NC}"
echo -e "${BOLD}${CYAN}  AeroStream Service Verification${NC}"
echo -e "${BOLD}${CYAN}  Target: ${VM_IP}${NC}"
echo -e "${BOLD}${CYAN}══════════════════════════════════════════════════${NC}"
echo ""

# ═══════════════════════════════════════════════════════════════
# 1. Container Health (via SSH + docker ps)
# ═══════════════════════════════════════════════════════════════
echo -e "${BOLD}Container Status${NC}"

EXPECTED_CONTAINERS=(
  "aerostream-backend"
  "aerostream-streaming"
  "aerostream-prometheus"
  "aerostream-grafana"
  "aerostream-node-exporter"
  "aerostream-cadvisor"
)

RUNNING_CONTAINERS=$(remote_exec "sudo docker ps --format '{{.Names}}' 2>/dev/null" || echo "")

for cname in "${EXPECTED_CONTAINERS[@]}"; do
  if echo "$RUNNING_CONTAINERS" | grep -q "^${cname}$"; then
    check_result 0 "${cname} is running"
  else
    check_result 1 "${cname} is NOT running"
  fi
done

echo ""

# ═══════════════════════════════════════════════════════════════
# 2. Endpoint Health Checks (from local machine)
# ═══════════════════════════════════════════════════════════════
echo -e "${BOLD}Endpoint Health Checks${NC}"

# Helper: HTTP check with timeout and expected status code
http_check() {
  local url="$1"
  local label="$2"
  local expected_code="${3:-200}"
  local response_code

  response_code=$(curl -s -o /dev/null -w "%{http_code}" \
    --connect-timeout 5 --max-time 10 "$url" 2>/dev/null || echo "000")

  if [[ "$response_code" == "$expected_code" ]]; then
    check_result 0 "${label} → HTTP ${response_code}"
  elif [[ "$response_code" == "000" ]]; then
    check_result 1 "${label} → Connection failed (timeout or refused)"
  else
    check_result 1 "${label} → HTTP ${response_code} (expected ${expected_code})"
  fi
}

# Helper: TCP port check
tcp_check() {
  local host="$1"
  local port="$2"
  local label="$3"

  if nc -z -w 5 "$host" "$port" 2>/dev/null; then
    check_result 0 "${label} → port ${port} open"
  elif timeout 5 bash -c "echo >/dev/tcp/${host}/${port}" 2>/dev/null; then
    check_result 0 "${label} → port ${port} open"
  else
    check_result 1 "${label} → port ${port} not reachable"
  fi
}

# Backend API
http_check "http://${VM_IP}:8000/health" "Backend health (http://${VM_IP}:8000/health)"

# Backend API — detailed response
log "Backend health response:"
HEALTH_RESPONSE=$(curl -s --connect-timeout 5 --max-time 10 "http://${VM_IP}:8000/health" 2>/dev/null || echo '{"error": "unreachable"}')
echo "  $HEALTH_RESPONSE"
echo ""

# Grafana
http_check "http://${VM_IP}:3000/api/health" "Grafana health (http://${VM_IP}:3000)"

# Prometheus
http_check "http://${VM_IP}:9090/-/healthy" "Prometheus health (http://${VM_IP}:9090)"

# MediaMTX API
http_check "http://${VM_IP}:9997/v3/paths/list" "MediaMTX API (http://${VM_IP}:9997)"

echo ""

# ═══════════════════════════════════════════════════════════════
# 3. Streaming Port Reachability
# ═══════════════════════════════════════════════════════════════
echo -e "${BOLD}Streaming Port Reachability${NC}"

tcp_check "$VM_IP" 1935 "RTMP ingest"
tcp_check "$VM_IP" 8554 "RTSP playback"
tcp_check "$VM_IP" 8889 "WebRTC HTTP"
tcp_check "$VM_IP" 8000 "Backend API"
tcp_check "$VM_IP" 9090 "Prometheus"
tcp_check "$VM_IP" 3000 "Grafana"

echo ""

# ═══════════════════════════════════════════════════════════════
# 4. Quick API Smoke Test
# ═══════════════════════════════════════════════════════════════
echo -e "${BOLD}API Smoke Test${NC}"

# Create a test stream
log "Creating test stream…"
CREATE_RESPONSE=$(curl -s --connect-timeout 5 --max-time 10 \
  -X POST "http://${VM_IP}:8000/api/streams" \
  -H "Content-Type: application/json" \
  -d '{"stream_id": "__verify_test__"}' 2>/dev/null || echo "")

if echo "$CREATE_RESPONSE" | grep -q '"stream_key"'; then
  check_result 0 "POST /api/streams — stream created"
  echo "  $CREATE_RESPONSE"
elif echo "$CREATE_RESPONSE" | grep -q "already exists"; then
  warn "Test stream already exists (from a previous run)"
  check_result 0 "POST /api/streams — stream already exists (OK)"
else
  check_result 1 "POST /api/streams — failed"
  echo "  Response: $CREATE_RESPONSE"
fi

# List streams
LIST_RESPONSE=$(curl -s --connect-timeout 5 --max-time 10 \
  "http://${VM_IP}:8000/api/streams" 2>/dev/null || echo "")

if echo "$LIST_RESPONSE" | grep -q '"count"'; then
  check_result 0 "GET /api/streams — streams listed"
else
  check_result 1 "GET /api/streams — failed"
fi

# Delete the test stream
DELETE_RESPONSE=$(curl -s --connect-timeout 5 --max-time 10 \
  -X DELETE "http://${VM_IP}:8000/api/streams/__verify_test__" 2>/dev/null || echo "")

if echo "$DELETE_RESPONSE" | grep -q '"deleted": true'; then
  check_result 0 "DELETE /api/streams/__verify_test__ — deleted"
else
  warn "DELETE may have failed (non-critical): $DELETE_RESPONSE"
fi

echo ""

# ═══════════════════════════════════════════════════════════════
# Summary
# ═══════════════════════════════════════════════════════════════
echo -e "${BOLD}${CYAN}══════════════════════════════════════════════════${NC}"
echo -e "${BOLD}  Results: ${PASSED}/${TOTAL} passed, ${FAILED} failed${NC}"
echo -e "${BOLD}${CYAN}══════════════════════════════════════════════════${NC}"
echo ""

if [[ $FAILED -eq 0 ]]; then
  echo -e "${BOLD}${GREEN}  All checks passed — AeroStream is fully operational.${NC}"
  echo ""
  echo -e "  ${BOLD}Endpoints:${NC}"
  echo -e "    API         : http://${VM_IP}:8000"
  echo -e "    API Docs    : http://${VM_IP}:8000/docs"
  echo -e "    RTMP ingest : rtmp://${VM_IP}/live/{stream_key}"
  echo -e "    RTSP play   : rtsp://${VM_IP}:8554/live/{stream_key}"
  echo -e "    WebRTC play : http://${VM_IP}:8889/live/{stream_key}"
  echo -e "    Grafana     : http://${VM_IP}:3000  (admin/admin)"
  echo -e "    Prometheus  : http://${VM_IP}:9090"
  echo ""
  exit 0
else
  echo -e "${BOLD}${RED}  ${FAILED} check(s) failed — review the output above.${NC}"
  echo ""
  exit 1
fi
