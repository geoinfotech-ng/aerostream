# AeroStream

Low-latency cloud streaming platform for broadcasting live DJI enterprise
drone controller feeds to remote viewers.

---

## What It Does

AeroStream captures the screen of a DJI enterprise controller, encodes it
with OBS Studio, and pushes a live RTMP stream to a Google Cloud VM. The VM
runs a MediaMTX streaming server that automatically converts the stream to
RTSP and WebRTC so viewers can watch in real time with sub-second latency.

```
DJI Controller → QtScrcpy → OBS Studio → RTMP → Cloud VM (MediaMTX) → RTSP / WebRTC → Viewers
```

---

## Quick Start

### One-Command Deployment

Deploy the entire platform to Google Cloud:

```bash
chmod +x scripts/*.sh
./scripts/deploy_all.sh
```

This provisions the VM, installs Docker, starts all services, and verifies
the deployment. Total time: ~5 minutes.

### Local Development

Run the backend and streaming server locally:

```bash
VM_IP=127.0.0.1 docker compose up -d --build
```

---

## Create and Use a Stream

```bash
# 1. Create a stream
curl -X POST http://VM_IP:8000/api/streams \
  -H "Content-Type: application/json" \
  -d '{"stream_id": "drone_01"}'

# 2. Configure OBS
#    Server:     rtmp://VM_IP/live
#    Stream Key: (from the response above)

# 3. Start streaming in OBS, then open in a browser:
#    http://VM_IP:8889/live/STREAM_KEY
```

---

## Architecture

```
┌──────────────┐  RTMP   ┌────────────────────────────────────────┐
│  OBS Studio  │────────▶│  Google Cloud VM                       │
│  (laptop)    │  :1935  │                                        │
└──────────────┘         │  ┌────────────┐  ┌─────────────────┐  │
                         │  │ MediaMTX   │  │ FastAPI Backend  │  │
                         │  │ :1935 RTMP │  │ :8000 API       │  │
                         │  │ :8554 RTSP │  └─────────────────┘  │
                         │  │ :8889 WebRTC│                       │
                         │  └─────┬──────┘  ┌─────────────────┐  │
                         │        │         │ Prometheus :9090 │  │
                         │        │         │ Grafana    :3000 │  │
                         │        │         └─────────────────┘  │
                         └────────┼──────────────────────────────┘
                     ┌────────────┼────────────┐
                     ▼            ▼             ▼
               ┌──────────┐ ┌──────────┐ ┌──────────┐
               │ VLC      │ │ ffplay   │ │ Browser  │
               │ (RTSP)   │ │ (RTSP)   │ │ (WebRTC) │
               └──────────┘ └──────────┘ └──────────┘
```

---

## Port Map

| Port | Protocol | Service |
|------|----------|---------|
| 1935 | TCP | RTMP ingest (OBS pushes here) |
| 8554 | TCP | RTSP playback |
| 8889 | TCP | WebRTC playback |
| 8000 | TCP | Backend API |
| 9090 | TCP | Prometheus |
| 3000 | TCP | Grafana (admin / admin) |

---

## Repository Structure

```
aerostream/
├── backend/              FastAPI service — stream keys and endpoint URLs
│   ├── app/
│   │   ├── api/          Route handlers (streams, health)
│   │   ├── services/     Key generation, link building, stream management
│   │   ├── models/       Domain models
│   │   ├── schemas/      Pydantic request/response schemas
│   │   ├── storage/      In-memory store
│   │   └── utils/        Logging
│   ├── Dockerfile
│   ├── requirements.txt
│   └── .env.example
│
├── streaming-server/     MediaMTX configuration and container
│   ├── mediamtx.yml
│   ├── Dockerfile
│   ├── entrypoint.sh
│   └── README.md
│
├── infrastructure/       Terraform for Google Cloud deployment
│   ├── terraform/
│   │   ├── provider.tf
│   │   ├── variables.tf
│   │   ├── compute_vm.tf
│   │   ├── firewall.tf
│   │   └── outputs.tf
│   ├── gcp/
│   │   └── startup-script.sh
│   └── README.md
│
├── monitoring/           Prometheus + Grafana observability stack
│   ├── prometheus/
│   │   └── prometheus.yml
│   ├── grafana/
│   │   ├── datasources.yml
│   │   ├── dashboard.yml
│   │   └── aerostream-dashboard.json
│   ├── docker/
│   │   └── docker-compose.monitoring.yml
│   └── README.md
│
├── scripts/              Deployment and operational scripts
│   ├── deploy_all.sh     One-command full deployment
│   ├── get_vm_ip.sh      Retrieve VM public IP
│   ├── vm_setup.sh       SSH in, install Docker, start services
│   ├── verify_services.sh  Post-deploy health checks
│   └── README.md
│
├── docs/                 Technical documentation
│   ├── architecture.md
│   ├── streaming_workflow.md
│   ├── obs_setup.md
│   ├── deployment_guide.md
│   ├── api_reference.md
│   └── troubleshooting.md
│
├── docker-compose.yml    Root compose file — all services
└── README.md             This file
```

---

## Prerequisites

| Tool | Version | Purpose |
|------|---------|---------|
| Docker | 24+ | Run all services |
| Docker Compose | 2.20+ | Orchestrate containers |
| Terraform | 1.5+ | Provision GCP infrastructure |
| gcloud CLI | Latest | GCP authentication and SSH |
| OBS Studio | 30+ | Capture and encode video |
| QtScrcpy | Latest | Mirror DJI controller screen |

---

## Deployment Options

### Option A — Automated (recommended)

```bash
./scripts/deploy_all.sh
```

Runs Terraform, configures the VM, starts everything, and verifies.

### Option B — Step by Step

```bash
# 1. Provision infrastructure
cd infrastructure/terraform
terraform init
terraform apply -var="project_id=dominos-485213"

# 2. Get the VM IP
cd ../../scripts
./get_vm_ip.sh

# 3. Set up the VM
./vm_setup.sh

# 4. Verify
./verify_services.sh
```

### Option C — Local Development

```bash
VM_IP=127.0.0.1 docker compose up -d --build
```

---

## API Endpoints

| Method | Path | Description |
|--------|------|-------------|
| `POST` | `/api/streams` | Create stream (returns ingest + playback URLs) |
| `GET` | `/api/streams` | List all active streams |
| `GET` | `/api/streams/{id}` | Get stream details |
| `DELETE` | `/api/streams/{id}` | Delete a stream |
| `GET` | `/health` | Service health check |
| `GET` | `/docs` | Interactive Swagger UI |

Full documentation: [docs/api_reference.md](docs/api_reference.md)

---

## Monitoring

Grafana is pre-configured with a dashboard showing VM resources, container
health, and network throughput.

| Service | URL | Credentials |
|---------|-----|-------------|
| Grafana | `http://VM_IP:3000` | admin / admin |
| Prometheus | `http://VM_IP:9090` | — |

---

## Documentation

| Document | Description |
|----------|-------------|
| [Architecture](docs/architecture.md) | System design, component interactions, port map |
| [Streaming Workflow](docs/streaming_workflow.md) | Full video pipeline with latency budget |
| [OBS Setup](docs/obs_setup.md) | Encoder settings for low-latency streaming |
| [Deployment Guide](docs/deployment_guide.md) | Step-by-step cloud deployment |
| [API Reference](docs/api_reference.md) | Endpoint documentation with examples |
| [Troubleshooting](docs/troubleshooting.md) | Diagnosis for common issues |

---

## Tear Down

Remove all cloud resources:

```bash
cd infrastructure/terraform
terraform destroy
```

Stop local containers:

```bash
docker compose down -v
```

---

## Tech Stack

| Component | Technology |
|-----------|------------|
| Streaming server | MediaMTX |
| Backend API | Python 3.11 / FastAPI |
| Infrastructure | Terraform / Google Cloud Compute Engine |
| Monitoring | Prometheus / Grafana |
| Containerisation | Docker / Docker Compose |
| Screen mirroring | QtScrcpy |
| Video capture | OBS Studio |
