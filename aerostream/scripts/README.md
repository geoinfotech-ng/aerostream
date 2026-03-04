# AeroStream Scripts

Operational scripts for deploying, configuring, and verifying the AeroStream
platform on Google Cloud.

---

## Quick Start

Deploy the entire platform with a single command:

```bash
chmod +x scripts/*.sh
./scripts/deploy_all.sh
```

This provisions the GCP infrastructure, installs Docker on the VM, starts all
services, and verifies everything is running.  Total time: approximately 5–8
minutes.

---

## Scripts

| Script | Purpose |
|--------|---------|
| `deploy_all.sh` | **Main entry point** — runs the full deployment pipeline end to end |
| `get_vm_ip.sh` | Retrieves the VM's external IP from Google Cloud |
| `vm_setup.sh` | SSHs into the VM, installs Docker, clones the repo, starts containers |
| `verify_services.sh` | Checks that all containers and endpoints are healthy |

---

## deploy_all.sh

The universal deployment script.  Orchestrates all four phases:

```
Phase 1 → Terraform init + apply (provisions VM + firewall rules)
Phase 2 → Retrieve VM external IP via gcloud
Phase 3 → SSH into VM, install Docker, clone repo, start services
Phase 4 → Verify all containers and endpoints are running
```

### Usage

```bash
# Full deployment with defaults (project: dominos-485213, zone: us-central1-a)
./scripts/deploy_all.sh

# Override project and zone
./scripts/deploy_all.sh --project my-project --zone europe-west1-b

# Skip Terraform (VM already exists, just re-setup)
./scripts/deploy_all.sh --skip-terraform

# Only verify services (everything already deployed)
./scripts/deploy_all.sh --verify-only
```

### Flags

| Flag | Description | Default |
|------|-------------|---------|
| `--project ID` | GCP project ID | `dominos-485213` |
| `--zone ZONE` | GCP zone | `us-central1-a` |
| `--region REGION` | GCP region | `us-central1` |
| `--vm NAME` | VM instance name | `aerostream-server` |
| `--repo URL` | Git repository URL | `https://github.com/your-org/aerostream.git` |
| `--branch BRANCH` | Git branch to deploy | `main` |
| `--skip-terraform` | Skip infrastructure provisioning | `false` |
| `--verify-only` | Only run verification checks | `false` |
| `-h`, `--help` | Show help and exit | — |

### Environment Variables

All flags can also be set via environment variables:

```bash
export GCP_PROJECT="dominos-485213"
export GCP_ZONE="us-central1-a"
export VM_NAME="aerostream-server"
export REPO_URL="https://github.com/your-org/aerostream.git"
export REPO_BRANCH="main"
export SSH_USER="ubuntu"

./scripts/deploy_all.sh
```

---

## get_vm_ip.sh

Retrieves the external IP of the AeroStream VM.

```bash
# Run standalone
./scripts/get_vm_ip.sh

# Override defaults
./scripts/get_vm_ip.sh --project my-project --zone us-west1-a --vm my-vm

# Source in another script
source ./scripts/get_vm_ip.sh
ip=$(get_vm_ip)
echo "VM is at $ip"
```

---

## vm_setup.sh

SSHs into the VM and performs the full server setup.  Requires the VM IP as
an argument.

```bash
./scripts/vm_setup.sh 34.120.88.21
```

What it does:

1. Waits for SSH to become available (retries for up to 5 minutes).
2. Installs Docker CE and the Docker Compose plugin.
3. Installs Git.
4. Clones the AeroStream repository to `/opt/aerostream`.
5. Generates a `docker-compose.yml` with the correct `VM_IP`.
6. Runs `docker compose up -d --build` to start all services.

The generated `docker-compose.yml` includes all six containers: backend,
streaming-server, Prometheus, Grafana, Node Exporter, and cAdvisor.

---

## verify_services.sh

Runs a comprehensive health check against a deployed AeroStream instance.

```bash
./scripts/verify_services.sh 34.120.88.21
```

Checks performed:

| Category | What it checks |
|----------|----------------|
| Container status | All 6 containers running (via SSH + `docker ps`) |
| HTTP endpoints | Backend `/health`, Grafana, Prometheus, MediaMTX API |
| Port reachability | TCP connectivity to ports 1935, 8554, 8889, 8000, 9090, 3000 |
| API smoke test | Creates a test stream, lists streams, deletes the test stream |

Exit codes:

- `0` — all checks passed
- `1` — one or more checks failed

---

## Prerequisites

The following tools must be installed on your local machine:

| Tool | Install |
|------|---------|
| Google Cloud SDK (`gcloud`) | https://cloud.google.com/sdk/docs/install |
| Terraform ≥ 1.5 | https://developer.hashicorp.com/terraform/install |
| `curl` | Pre-installed on most systems |

You must also be authenticated with Google Cloud:

```bash
gcloud auth login
gcloud auth application-default login
gcloud config set project dominos-485213
```

---

## Deployment Workflow Diagram

```
  Local Machine                          Google Cloud
  ─────────────                          ────────────

  deploy_all.sh
       │
       ├─▶ terraform init + apply ──────▶ Creates VM + firewall rules
       │
       ├─▶ get_vm_ip.sh ───────────────▶ Reads VM external IP
       │
       ├─▶ vm_setup.sh ────── SSH ─────▶ Installs Docker
       │                                  Clones repository
       │                                  Writes docker-compose.yml
       │                                  docker compose up -d --build
       │
       └─▶ verify_services.sh ─────────▶ Checks containers (SSH)
                                          Checks endpoints (HTTP)
                                          Runs API smoke test
```

---

## Troubleshooting

**Terraform fails with permission errors:**

```bash
gcloud auth application-default login
gcloud services enable compute.googleapis.com --project=dominos-485213
```

**SSH connection times out:**

The VM takes 1–2 minutes to boot.  `vm_setup.sh` retries automatically for
up to 5 minutes.  If it still fails, check that the SSH firewall rule exists:

```bash
gcloud compute firewall-rules list --filter="name~aerostream" --project=dominos-485213
```

**Containers fail to start:**

SSH into the VM and check logs:

```bash
gcloud compute ssh ubuntu@aerostream-server --zone=us-central1-a --project=dominos-485213
cd /opt/aerostream
sudo docker compose logs --tail 50
```

**Ports not reachable:**

Verify firewall rules allow traffic on the required ports.  See the
troubleshooting guide in `docs/troubleshooting.md` for detailed steps.
