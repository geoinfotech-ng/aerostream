#!/usr/bin/env bash
###############################################
# AeroStream – Universal Deployment Script
#
# Deploys the entire AeroStream platform from
# scratch with a single command:
#
#   1. Provisions GCP infrastructure (Terraform)
#   2. Retrieves VM external IP
#   3. SSHs into VM and installs Docker
#   4. Clones the AeroStream repo
#   5. Starts all services via docker compose
#   6. Verifies everything is running
#
# Usage:
#   ./deploy_all.sh
#   ./deploy_all.sh --project dominos-485213 --zone us-central1-a
#   ./deploy_all.sh --skip-terraform   # skip infra, just setup VM
#   ./deploy_all.sh --verify-only      # only run verification
#
# Environment variables (all have defaults):
#   GCP_PROJECT    GCP_ZONE    VM_NAME
#   REPO_URL       REPO_BRANCH SSH_USER
###############################################
set -euo pipefail

# ── Defaults ─────────────────────────────────────────────────
export GCP_PROJECT="${GCP_PROJECT:-dominos-485213}"
export GCP_ZONE="${GCP_ZONE:-us-central1-a}"
export GCP_REGION="${GCP_REGION:-us-central1}"
export VM_NAME="${VM_NAME:-aerostream-server}"
export SSH_USER="${SSH_USER:-ubuntu}"
export REPO_URL="${REPO_URL:-https://github.com/your-org/aerostream.git}"
export REPO_BRANCH="${REPO_BRANCH:-main}"

SKIP_TERRAFORM=false
VERIFY_ONLY=false

# ── Colours ──────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

log()     { echo -e "${CYAN}[deploy]${NC} $*"; }
ok()      { echo -e "${GREEN}[deploy]${NC} $*"; }
warn()    { echo -e "${YELLOW}[deploy]${NC} $*"; }
err()     { echo -e "${RED}[deploy]${NC} $*" >&2; }
banner()  { echo -e "\n${BOLD}${CYAN}═══════════════════════════════════════════════════════${NC}"; echo -e "${BOLD}${CYAN}  $*${NC}"; echo -e "${BOLD}${CYAN}═══════════════════════════════════════════════════════${NC}\n"; }

# ── Parse flags ──────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project)         GCP_PROJECT="$2"; shift 2 ;;
    --zone)            GCP_ZONE="$2";    shift 2 ;;
    --region)          GCP_REGION="$2";  shift 2 ;;
    --vm)              VM_NAME="$2";     shift 2 ;;
    --repo)            REPO_URL="$2";    shift 2 ;;
    --branch)          REPO_BRANCH="$2"; shift 2 ;;
    --skip-terraform)  SKIP_TERRAFORM=true; shift ;;
    --verify-only)     VERIFY_ONLY=true;    shift ;;
    -h|--help)
      echo "Usage: $0 [OPTIONS]"
      echo ""
      echo "Options:"
      echo "  --project ID        GCP project (default: dominos-485213)"
      echo "  --zone ZONE         GCP zone (default: us-central1-a)"
      echo "  --region REGION     GCP region (default: us-central1)"
      echo "  --vm NAME           VM instance name (default: aerostream-server)"
      echo "  --repo URL          Git repository URL"
      echo "  --branch BRANCH     Git branch (default: main)"
      echo "  --skip-terraform    Skip Terraform, go straight to VM setup"
      echo "  --verify-only       Only run service verification"
      echo "  -h, --help          Show this help"
      exit 0
      ;;
    *) err "Unknown flag: $1"; exit 1 ;;
  esac
done

# ── Resolve script paths ────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TERRAFORM_DIR="${PROJECT_ROOT}/infrastructure/terraform"

# ── Prerequisite checks ─────────────────────────────────────
check_prereqs() {
  local missing=()

  command -v gcloud    &>/dev/null || missing+=("gcloud (Google Cloud SDK)")
  command -v terraform &>/dev/null || missing+=("terraform")
  command -v curl      &>/dev/null || missing+=("curl")

  if [[ ${#missing[@]} -gt 0 ]]; then
    err "Missing required tools:"
    for tool in "${missing[@]}"; do
      err "  - $tool"
    done
    exit 1
  fi

  # Verify gcloud auth
  if ! gcloud auth list --filter="status:ACTIVE" --format="value(account)" &>/dev/null; then
    err "gcloud is not authenticated. Run: gcloud auth application-default login"
    exit 1
  fi
}

# ── Timer ────────────────────────────────────────────────────
DEPLOY_START=$(date +%s)

elapsed() {
  local now end_time duration mins secs
  now=$(date +%s)
  duration=$((now - DEPLOY_START))
  mins=$((duration / 60))
  secs=$((duration % 60))
  echo "${mins}m ${secs}s"
}

###############################################
# PHASE 0 — Prerequisites
###############################################
banner "AeroStream Universal Deployment"

log "Configuration:"
log "  Project     : ${GCP_PROJECT}"
log "  Region      : ${GCP_REGION}"
log "  Zone        : ${GCP_ZONE}"
log "  VM          : ${VM_NAME}"
log "  Repository  : ${REPO_URL}"
log "  Branch      : ${REPO_BRANCH}"
log "  Skip TF     : ${SKIP_TERRAFORM}"
log "  Verify only : ${VERIFY_ONLY}"
echo ""

check_prereqs
ok "All prerequisites satisfied"

###############################################
# VERIFY-ONLY shortcut
###############################################
if [[ "$VERIFY_ONLY" == true ]]; then
  banner "Phase: Verify Only"

  # Get IP
  source "${SCRIPT_DIR}/get_vm_ip.sh"
  VM_IP=$(get_vm_ip)
  ok "VM IP: ${VM_IP}"

  # Run verification
  bash "${SCRIPT_DIR}/verify_services.sh" "$VM_IP"
  exit $?
fi

###############################################
# PHASE 1 — Terraform
###############################################
if [[ "$SKIP_TERRAFORM" == false ]]; then
  banner "Phase 1/4 — Provisioning Infrastructure"

  if [[ ! -d "$TERRAFORM_DIR" ]]; then
    err "Terraform directory not found: $TERRAFORM_DIR"
    err "Expected path: infrastructure/terraform/"
    exit 1
  fi

  cd "$TERRAFORM_DIR"

  # Write terraform.tfvars automatically
  log "Writing terraform.tfvars…"
  cat > terraform.tfvars <<EOF
project_id   = "${GCP_PROJECT}"
region       = "${GCP_REGION}"
zone         = "${GCP_ZONE}"
vm_name      = "${VM_NAME}"
machine_type = "e2-standard-4"
disk_size    = 50
repo_url     = "${REPO_URL}"
repo_branch  = "${REPO_BRANCH}"
EOF
  ok "terraform.tfvars written"

  # Init
  log "Running terraform init…"
  terraform init -input=false -no-color 2>&1 | while IFS= read -r line; do
    echo "  [tf] $line"
  done
  ok "Terraform initialised"

  # Plan
  log "Running terraform plan…"
  terraform plan -input=false -no-color -out=tfplan 2>&1 | while IFS= read -r line; do
    echo "  [tf] $line"
  done
  ok "Terraform plan created"

  # Apply
  log "Running terraform apply…"
  terraform apply -input=false -no-color -auto-approve tfplan 2>&1 | while IFS= read -r line; do
    echo "  [tf] $line"
  done
  ok "Terraform apply complete ($(elapsed) elapsed)"

  # Clean up plan file
  rm -f tfplan

  cd "$PROJECT_ROOT"
else
  log "Skipping Terraform (--skip-terraform flag set)"
fi

###############################################
# PHASE 2 — Retrieve VM IP
###############################################
banner "Phase 2/4 — Retrieving VM IP"

source "${SCRIPT_DIR}/get_vm_ip.sh"
VM_IP=$(get_vm_ip)
export VM_IP

ok "VM external IP: ${VM_IP}"
log "Elapsed: $(elapsed)"

###############################################
# PHASE 3 — VM Setup
###############################################
banner "Phase 3/4 — Configuring VM"

log "Waiting 30 seconds for VM to finish booting…"
sleep 30

bash "${SCRIPT_DIR}/vm_setup.sh" "$VM_IP"
ok "VM setup complete ($(elapsed) elapsed)"

###############################################
# PHASE 4 — Verification
###############################################
banner "Phase 4/4 — Verifying Services"

log "Waiting 30 seconds for containers to stabilise…"
sleep 30

VERIFY_EXIT=0
bash "${SCRIPT_DIR}/verify_services.sh" "$VM_IP" || VERIFY_EXIT=$?

###############################################
# Summary
###############################################
DEPLOY_END=$(date +%s)
TOTAL_DURATION=$(( DEPLOY_END - DEPLOY_START ))
TOTAL_MINS=$(( TOTAL_DURATION / 60 ))
TOTAL_SECS=$(( TOTAL_DURATION % 60 ))

echo ""
echo -e "${BOLD}${CYAN}═══════════════════════════════════════════════════════${NC}"
echo -e "${BOLD}${CYAN}  AeroStream Deployment Complete${NC}"
echo -e "${BOLD}${CYAN}═══════════════════════════════════════════════════════${NC}"
echo ""
echo -e "  ${BOLD}Duration:${NC}    ${TOTAL_MINS}m ${TOTAL_SECS}s"
echo -e "  ${BOLD}VM IP:${NC}       ${VM_IP}"
echo -e "  ${BOLD}Project:${NC}     ${GCP_PROJECT}"
echo -e "  ${BOLD}Zone:${NC}        ${GCP_ZONE}"
echo ""
echo -e "  ${BOLD}Service Endpoints:${NC}"
echo -e "    Backend API  : http://${VM_IP}:8000"
echo -e "    API Docs     : http://${VM_IP}:8000/docs"
echo -e "    RTMP ingest  : rtmp://${VM_IP}/live/{stream_key}"
echo -e "    RTSP play    : rtsp://${VM_IP}:8554/live/{stream_key}"
echo -e "    WebRTC play  : http://${VM_IP}:8889/live/{stream_key}"
echo -e "    Grafana      : http://${VM_IP}:3000  (admin/admin)"
echo -e "    Prometheus   : http://${VM_IP}:9090"
echo ""
echo -e "  ${BOLD}Next Steps:${NC}"
echo -e "    1. Create a stream:  curl -X POST http://${VM_IP}:8000/api/streams -H 'Content-Type: application/json' -d '{\"stream_id\":\"drone_01\"}'"
echo -e "    2. Configure OBS:    Server → rtmp://${VM_IP}/live   Key → (from API response)"
echo -e "    3. Start streaming in OBS"
echo -e "    4. Open browser:     http://${VM_IP}:8889/live/{stream_key}"
echo ""
echo -e "  ${BOLD}SSH:${NC}"
echo -e "    gcloud compute ssh ${SSH_USER}@${VM_NAME} --zone=${GCP_ZONE} --project=${GCP_PROJECT}"
echo ""
echo -e "${BOLD}${CYAN}═══════════════════════════════════════════════════════${NC}"

exit $VERIFY_EXIT
