# AeroStream Monitoring

Prometheus + Grafana monitoring stack for the AeroStream drone streaming
platform.  Provides real-time visibility into VM resources, container
health, network throughput, and streaming server performance.

---

## What's Included

| Service | Port | Purpose |
|---------|------|---------|
| Prometheus | 9090 | Metrics collection and storage |
| Grafana | 3000 | Dashboards and visualization |
| Node Exporter | 9100 | VM hardware and OS metrics |
| cAdvisor | 8080 | Per-container CPU, memory, network, I/O |

### Scrape Targets

Prometheus is configured to scrape the following:

| Target | Endpoint | Metrics |
|--------|----------|---------|
| Node Exporter | `:9100` | CPU, memory, disk, network, load average |
| Prometheus | `:9090` | Self-monitoring |
| MediaMTX | `:9997/metrics` | Active paths, readers, bytes in/out |
| FastAPI backend | `:8000/health` | Service liveness |
| cAdvisor | `:8080` | Container-level resource usage |

---

## Quick Start

### 1. Start the Monitoring Stack

```bash
cd monitoring/docker
docker compose -f docker-compose.monitoring.yml up -d
```

### 2. Verify Services

```bash
docker ps --filter label=component=monitoring
```

All four containers should show `Up`:

```
aerostream-prometheus      0.0.0.0:9090->9090/tcp
aerostream-grafana         0.0.0.0:3000->3000/tcp
aerostream-node-exporter   0.0.0.0:9100->9100/tcp
aerostream-cadvisor        0.0.0.0:8080->8080/tcp
```

---

## Accessing the Interfaces

### Prometheus

```
http://VM_IP:9090
```

Useful pages:

- **Targets** — `http://VM_IP:9090/targets` — check which scrape jobs are healthy.
- **Graph** — `http://VM_IP:9090/graph` — ad-hoc PromQL queries.

### Grafana

```
http://VM_IP:3000
```

Default credentials:

| Field | Value |
|-------|-------|
| Username | `admin` |
| Password | `admin` |

On first login Grafana will prompt you to change the password.  The
**AeroStream Platform Overview** dashboard is pre-loaded and set as the
home dashboard automatically.

---

## Pre-Built Dashboard

The provisioned dashboard includes four sections:

**VM Overview** — Gauge panels for CPU, memory, and disk usage plus uptime.

**Network Traffic** — Time series of bytes received and transmitted per
network interface, filtered to exclude loopback and Docker virtual interfaces.

**CPU & Memory Detail** — Stacked time series breaking CPU into user / system /
iowait and memory into used / buffers / cached / available.

**Container Metrics** — CPU, memory, and network I/O for each `aerostream-*`
container reported by cAdvisor.

---

## Useful PromQL Queries

### VM Resource Usage

```promql
# CPU usage percentage
100 - (avg(rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)

# Memory usage percentage
(1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)) * 100

# Disk usage percentage (root partition)
(1 - (node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"})) * 100
```

### Network Throughput

```promql
# Inbound bytes/s (physical interfaces only)
rate(node_network_receive_bytes_total{device!~"lo|veth.*|br-.*|docker0"}[5m])

# Outbound bytes/s
rate(node_network_transmit_bytes_total{device!~"lo|veth.*|br-.*|docker0"}[5m])
```

### Container Health

```promql
# CPU per container
rate(container_cpu_usage_seconds_total{name=~"aerostream.*"}[5m]) * 100

# Memory per container
container_memory_usage_bytes{name=~"aerostream.*"}
```

---

## Stopping the Stack

```bash
cd monitoring/docker
docker compose -f docker-compose.monitoring.yml down
```

To also remove stored metrics and dashboard state:

```bash
docker compose -f docker-compose.monitoring.yml down -v
```

---

## Integrating with the Main Stack

If you want to run monitoring alongside the application containers in a
single Compose invocation, merge the monitoring compose file:

```bash
docker compose \
  -f /opt/aerostream/docker-compose.yml \
  -f /opt/aerostream/monitoring/docker/docker-compose.monitoring.yml \
  up -d
```

---

## Adding the Monitoring Ports to the Firewall

If the monitoring stack runs on the GCE VM, add a firewall rule for ports
`3000` (Grafana) and `9090` (Prometheus).  You can either add this to the
Terraform config or create it manually:

```bash
gcloud compute firewall-rules create aerostream-allow-monitoring \
  --allow tcp:3000,tcp:9090 \
  --target-tags aerostream \
  --description "Allow Grafana and Prometheus access"
```

For production deployments, restrict `--source-ranges` to your team's IP
addresses rather than allowing `0.0.0.0/0`.

---

## File Reference

```
monitoring/
├── prometheus/
│   └── prometheus.yml                # Scrape configuration
├── grafana/
│   ├── datasources.yml               # Auto-provision Prometheus datasource
│   ├── dashboard.yml                  # Dashboard provisioning config
│   └── aerostream-dashboard.json      # Pre-built overview dashboard
├── docker/
│   └── docker-compose.monitoring.yml  # Full monitoring stack
└── README.md                          # This file
```
