#!/usr/bin/env bash
###############################################
# AeroStream – Get VM External IP
#
# Retrieves the external IP of the AeroStream
# Compute Engine VM from Google Cloud.
#
# Usage:
#   ./get_vm_ip.sh
#   ./get_vm_ip.sh --project my-project --zone us-central1-a --vm aerostream-server
#
# Can also be sourced by other scripts:
#   source ./get_vm_ip.sh
#   ip=$(get_vm_ip)
###############################################
set -euo pipefail

# ── Defaults (override with flags or env vars) ──────────────
GCP_PROJECT="${GCP_PROJECT:-dominos-485213}"
GCP_ZONE="${GCP_ZONE:-us-central1-a}"
VM_NAME="${VM_NAME:-aerostream-server}"

# ── Colours ──────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log()   { echo -e "${CYAN}[get_vm_ip]${NC} $*"; }
ok()    { echo -e "${GREEN}[get_vm_ip]${NC} $*"; }
warn()  { echo -e "${YELLOW}[get_vm_ip]${NC} $*"; }
err()   { echo -e "${RED}[get_vm_ip]${NC} $*" >&2; }

# ── Parse flags ──────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) GCP_PROJECT="$2"; shift 2 ;;
    --zone)    GCP_ZONE="$2";    shift 2 ;;
    --vm)      VM_NAME="$2";     shift 2 ;;
    -h|--help)
      echo "Usage: $0 [--project ID] [--zone ZONE] [--vm NAME]"
      exit 0
      ;;
    *) err "Unknown flag: $1"; exit 1 ;;
  esac
done

# ── Prerequisite check ──────────────────────────────────────
if ! command -v gcloud &>/dev/null; then
  err "gcloud CLI not found. Install it from https://cloud.google.com/sdk/docs/install"
  exit 1
fi

# ── Function (so other scripts can source this file) ────────
get_vm_ip() {
  local ip
  ip=$(gcloud compute instances describe "$VM_NAME" \
    --project="$GCP_PROJECT" \
    --zone="$GCP_ZONE" \
    --format="value(networkInterfaces[0].accessConfigs[0].natIP)" 2>/dev/null)

  if [[ -z "$ip" ]]; then
    # Fallback: try listing all instances and grep
    ip=$(gcloud compute instances list \
      --project="$GCP_PROJECT" \
      --filter="name=$VM_NAME AND zone:$GCP_ZONE" \
      --format="value(EXTERNAL_IP)" 2>/dev/null)
  fi

  if [[ -z "$ip" ]]; then
    err "Could not retrieve external IP for VM '$VM_NAME'"
    err "  project : $GCP_PROJECT"
    err "  zone    : $GCP_ZONE"
    return 1
  fi

  echo "$ip"
}

# ── Main (only runs if script is executed, not sourced) ─────
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  log "Fetching external IP for VM '$VM_NAME'…"
  log "  project : $GCP_PROJECT"
  log "  zone    : $GCP_ZONE"

  VM_IP=$(get_vm_ip)
  ok "VM external IP: $VM_IP"
fi
