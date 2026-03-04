# Deployment Guide

Step-by-step instructions for deploying the AeroStream platform from scratch
on Google Cloud.

---

## Prerequisites

Before you begin, ensure you have:

1. **Google Cloud account** with billing enabled.
2. **gcloud CLI** installed and authenticated:
   ```bash
   gcloud auth application-default login
   ```
3. **Terraform ≥ 1.5** installed:
   ```bash
   terraform -version
   ```
4. **Compute Engine API** enabled in your project:
   ```bash
   gcloud services enable compute.googleapis.com
   ```
5. **Git** installed on your local machine.

---

## Step 1 — Clone the Repository

```bash
git clone https://github.com/your-org/aerostream.git
cd aerostream
```

Verify the project structure:

```
aerostream/
├── backend/
├── streaming-server/
├── infrastructure/
├── monitoring/
├── scripts/
└── docs/
```

---

## Step 2 — Configure Terraform Variables

Create a `terraform.tfvars` file in the `infrastructure/terraform/` directory:

```bash
cd infrastructure/terraform
```

```hcl
# terraform.tfvars

project_id   = "my-gcp-project-id"
region       = "us-central1"
zone         = "us-central1-a"
vm_name      = "aerostream-server"
machine_type = "e2-standard-4"
disk_size    = 50
repo_url     = "https://github.com/your-org/aerostream.git"
repo_branch  = "main"
```

Choose a **region close to the operator's location** to minimise RTMP ingest
latency.  Common choices:

| Operator Location | Recommended Region |
|-------------------|--------------------|
| US East | us-east1 |
| US Central | us-central1 |
| US West | us-west1 |
| Europe | europe-west1 |
| Asia Pacific | asia-southeast1 |

---

## Step 3 — Provision the Infrastructure

```bash
# Download provider plugins
terraform init

# Preview the resources that will be created
terraform plan

# Create the VM and firewall rules
terraform apply
```

Type `yes` when prompted.  Terraform will output the VM's external IP and
other useful information:

```
Apply complete! Resources: 6 added.

Outputs:

api_base_url         = "http://34.120.88.21:8000"
rtmp_ingest_url      = "rtmp://34.120.88.21/live"
rtsp_playback_base   = "rtsp://34.120.88.21:8554"
vm_external_ip       = "34.120.88.21"
webrtc_playback_base = "http://34.120.88.21:8889"
ssh_command          = "gcloud compute ssh ubuntu@aerostream-server --zone=us-central1-a --project=my-gcp-project-id"
```

Save the `vm_external_ip` — you'll need it for OBS configuration.

---

## Step 4 — Wait for Startup

The VM's startup script runs automatically after creation.  It installs
Docker, clones the repository, builds the containers, and starts them.

This takes approximately 2–4 minutes.  Monitor progress by SSHing into the
VM and tailing the startup log:

```bash
# SSH in using the command from Terraform output
gcloud compute ssh ubuntu@aerostream-server \
  --zone=us-central1-a \
  --project=my-gcp-project-id

# Watch the startup log
tail -f /var/log/aerostream-startup.log
```

You'll see a completion message when everything is ready:

```
=========================================
  AeroStream startup complete
  VM IP  : 34.120.88.21
  API    : http://34.120.88.21:8000/health
  RTMP   : rtmp://34.120.88.21/live/{key}
  RTSP   : rtsp://34.120.88.21:8554/live/{key}
  WebRTC : http://34.120.88.21:8889/live/{key}
=========================================
```

---

## Step 5 — Verify the Services

### Check Containers

```bash
docker ps
```

You should see two running containers:

```
CONTAINER ID   IMAGE                    STATUS          PORTS
abc123...      aerostream-backend       Up 2 minutes    (host network)
def456...      aerostream-streaming     Up 2 minutes    (host network)
```

### Check the Backend API

```bash
curl http://VM_IP:8000/health
```

Expected response:

```json
{
  "status": "healthy",
  "service": "AeroStream Backend",
  "version": "0.1.0",
  "timestamp": "2026-03-04T12:00:00+00:00"
}
```

### Check MediaMTX

```bash
curl http://VM_IP:9997/v3/paths/list
```

Expected response (no streams yet):

```json
{
  "itemCount": 0,
  "pageCount": 0,
  "items": []
}
```

---

## Step 6 — Create a Stream

Use the backend API to generate a stream key:

```bash
curl -X POST http://VM_IP:8000/api/streams \
  -H "Content-Type: application/json" \
  -d '{"stream_id": "drone_m400_01"}'
```

Response:

```json
{
  "stream_id": "drone_m400_01",
  "stream_key": "a3f8c9d1e2b4567890abcdef12345678",
  "rtmp_ingest": "rtmp://34.120.88.21:1935/live/a3f8c9d1e2b4567890abcdef12345678",
  "rtsp_playback": "rtsp://34.120.88.21:8554/a3f8c9d1e2b4567890abcdef12345678",
  "webrtc_playback": "http://34.120.88.21:8889/a3f8c9d1e2b4567890abcdef12345678",
  "status": "active",
  "created_at": "2026-03-04T12:00:00+00:00"
}
```

---

## Step 7 — Configure OBS and Start Streaming

1. Open OBS Studio on the operator's laptop.
2. Go to **Settings → Stream**:
   - Service: **Custom...**
   - Server: `rtmp://34.120.88.21/live`
   - Stream Key: `a3f8c9d1e2b4567890abcdef12345678`
3. Click **Start Streaming**.

See [obs_setup.md](obs_setup.md) for detailed encoder settings.

---

## Step 8 — View the Stream

### WebRTC (browser, lowest latency)

```
http://34.120.88.21:8889/live/a3f8c9d1e2b4567890abcdef12345678
```

### RTSP (VLC)

```bash
vlc rtsp://34.120.88.21:8554/live/a3f8c9d1e2b4567890abcdef12345678
```

---

## Step 9 — Start Monitoring (Optional)

SSH into the VM and start the monitoring stack:

```bash
cd /opt/aerostream/monitoring/docker
docker compose -f docker-compose.monitoring.yml up -d
```

Access the dashboards:

| Service | URL | Credentials |
|---------|-----|-------------|
| Grafana | `http://VM_IP:3000` | admin / admin |
| Prometheus | `http://VM_IP:9090` | — |

If the monitoring ports are not open, add a firewall rule:

```bash
gcloud compute firewall-rules create aerostream-allow-monitoring \
  --allow tcp:3000,tcp:9090 \
  --target-tags aerostream \
  --description "Allow Grafana and Prometheus"
```

---

## Updating the Deployment

To deploy a new version of the code:

```bash
# SSH into the VM
gcloud compute ssh ubuntu@aerostream-server --zone=us-central1-a

# Pull latest code
cd /opt/aerostream
git pull origin main

# Rebuild and restart containers
docker compose down
docker compose up -d --build
```

---

## Tearing Down

Remove all cloud resources:

```bash
cd infrastructure/terraform
terraform destroy
```

Type `yes` to confirm.  The VM, disks, and firewall rules will be deleted.

---

## Quick Reference

| Action | Command |
|--------|---------|
| Get VM IP | `terraform output vm_external_ip` |
| SSH into VM | `gcloud compute ssh ubuntu@aerostream-server --zone=ZONE` |
| View containers | `docker ps` |
| View logs | `docker compose logs -f` |
| Create stream | `curl -X POST http://VM_IP:8000/api/streams -H "Content-Type: application/json" -d '{"stream_id":"NAME"}'` |
| List streams | `curl http://VM_IP:8000/api/streams` |
| Check health | `curl http://VM_IP:8000/health` |
| Destroy infra | `terraform destroy` |
