# AeroStream Infrastructure

Terraform configuration that deploys the AeroStream streaming platform to
Google Cloud Compute Engine.

---

## What Gets Created

| Resource | Purpose |
|----------|---------|
| `google_compute_instance` | VM running the backend API + MediaMTX streaming server |
| `google_compute_firewall` × 5 | Rules allowing RTMP, RTSP, WebRTC, API, and SSH traffic |

The VM startup script automatically installs Docker, clones the AeroStream
repository, and starts both containers with `docker compose`.

---

## Prerequisites

1. **Google Cloud SDK** — install from https://cloud.google.com/sdk/docs/install
2. **Terraform ≥ 1.5** — install from https://developer.hashicorp.com/terraform/install
3. **A GCP project** with billing enabled and the Compute Engine API activated:
   ```bash
   gcloud services enable compute.googleapis.com
   ```
4. **Authenticated CLI**:
   ```bash
   gcloud auth application-default login
   ```

---

## Deployment

### 1. Configure Variables

Create a `terraform.tfvars` file inside the `terraform/` directory:

```hcl
project_id  = "my-gcp-project-id"
region      = "us-central1"
zone        = "us-central1-a"
vm_name     = "aerostream-server"
machine_type = "e2-standard-4"
disk_size   = 50
repo_url    = "https://github.com/your-org/aerostream.git"
repo_branch = "main"
```

### 2. Initialize Terraform

```bash
cd infrastructure/terraform
terraform init
```

This downloads the Google Cloud provider plugin.

### 3. Review the Execution Plan

```bash
terraform plan
```

Inspect the resources that will be created. No changes are applied yet.

### 4. Deploy

```bash
terraform apply
```

Type `yes` when prompted. Terraform will create the VM and firewall rules.
The startup script runs in the background — allow 2–3 minutes for Docker
to install and the containers to build.

### 5. Retrieve the VM Public IP

```bash
terraform output vm_external_ip
```

Or retrieve all outputs at once:

```bash
terraform output
```

Example output:

```
api_base_url         = "http://34.120.88.21:8000"
rtmp_ingest_url      = "rtmp://34.120.88.21/live"
rtsp_playback_base   = "rtsp://34.120.88.21:8554"
vm_external_ip       = "34.120.88.21"
webrtc_playback_base = "http://34.120.88.21:8889"
ssh_command          = "gcloud compute ssh ubuntu@aerostream-server --zone=us-central1-a --project=my-gcp-project-id"
```

---

## SSH into the VM

Use the command from Terraform output:

```bash
gcloud compute ssh ubuntu@aerostream-server \
  --zone=us-central1-a \
  --project=my-gcp-project-id
```

Once connected you can check container status:

```bash
docker ps
docker compose -f /opt/aerostream/docker-compose.yml logs -f
```

The startup log is also available at:

```bash
cat /var/log/aerostream-startup.log
```

---

## Verifying the Deployment

### Health Check

```bash
curl http://VM_IP:8000/health
```

### Create a Test Stream

```bash
curl -X POST http://VM_IP:8000/api/streams \
  -H "Content-Type: application/json" \
  -d '{"stream_id": "drone_m400_01"}'
```

The response contains the RTMP ingest URL and playback URLs. Configure OBS
with the returned `rtmp_ingest` value and start streaming.

### MediaMTX Status

```bash
curl http://VM_IP:9997/v3/paths/list
```

---

## Tearing Down

```bash
cd infrastructure/terraform
terraform destroy
```

Type `yes` to confirm. All cloud resources will be deleted.

---

## Architecture Reference

```
┌──────────────────────────────────────────────────────────────┐
│  Google Cloud Compute Engine VM (e2-standard-4)              │
│                                                              │
│  ┌────────────────────┐    ┌───────────────────────────────┐ │
│  │  aerostream-backend│    │  aerostream-streaming         │ │
│  │  (FastAPI :8000)   │    │  (MediaMTX)                   │ │
│  │                    │    │    RTMP  :1935                 │ │
│  │  Stream management │    │    RTSP  :8554                 │ │
│  │  Key generation    │    │    WebRTC :8889                │ │
│  │  URL building      │    │    API   :9997                 │ │
│  └────────────────────┘    └───────────────────────────────┘ │
│                                                              │
│  Firewall: 22, 1935, 8000, 8554, 8889 (+UDP 8000-8001,8189)│
└──────────────────────────────────────────────────────────────┘
```

---

## File Reference

```
infrastructure/
├── terraform/
│   ├── provider.tf       # Google Cloud provider + Terraform version
│   ├── variables.tf      # All configurable inputs
│   ├── compute_vm.tf     # Compute Engine instance resource
│   ├── firewall.tf       # Firewall rules for each protocol
│   └── outputs.tf        # VM IP, SSH command, streaming URLs
├── gcp/
│   └── startup-script.sh # Installs Docker, clones repo, starts containers
└── README.md             # This file
```
