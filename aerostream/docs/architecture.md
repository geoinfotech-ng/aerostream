# AeroStream Architecture

## Overview

AeroStream is a low-latency cloud streaming platform designed to broadcast
live controller displays from DJI enterprise drones to remote viewers.  The
system captures the screen of a DJI controller, encodes it as a video stream,
pushes it to a cloud server, and distributes it to viewers using real-time
protocols.

The platform is built from six components that form a pipeline from physical
hardware to browser-based playback.

---

## System Diagram

```
                        LOCAL CAPTURE LAYER                          CLOUD LAYER
┌─────────────┐    USB     ┌─────────────┐   Window    ┌─────────┐       ┌──────────────────────────────────────────────┐
│ DJI RC Plus │───────────▶│  QtScrcpy   │────Capture──▶│  OBS    │       │  Google Cloud Compute Engine VM               │
│ Controller  │   (ADB)    │  (mirror)   │             │ Studio  │       │                                              │
└─────────────┘            └─────────────┘             └────┬────┘       │  ┌──────────────┐    ┌───────────────────┐   │
                                                            │            │  │  MediaMTX     │    │  FastAPI Backend   │   │
                                                     RTMP   │            │  │               │    │                   │   │
                                                     :1935  │            │  │  RTMP  :1935  │    │  HTTP  :8000      │   │
                                                            └───────────────▶  RTSP  :8554  │    │  Stream keys      │   │
                                                                         │  │  WebRTC :8889 │    │  Ingest URLs      │   │
                                                                         │  │  API   :9997  │    │  Playback URLs    │   │
                                                                         │  └──────┬───────┘    └───────────────────┘   │
                                                                         │         │                                    │
                                                                         │  ┌──────┴───────────────────────────────┐   │
                                                                         │  │  Monitoring                          │   │
                                                                         │  │  Prometheus :9090  Grafana :3000     │   │
                                                                         │  │  Node Exporter :9100  cAdvisor :8080 │   │
                                                                         │  └──────────────────────────────────────┘   │
                                                                         └──────────────────────────────────────────────┘
                                                                                    │
                                                              ┌─────────────────────┼─────────────────────┐
                                                              │                     │                     │
                                                              ▼                     ▼                     ▼
                                                        ┌───────────┐       ┌─────────────┐       ┌─────────────┐
                                                        │  VLC      │       │  ffplay     │       │  Browser    │
                                                        │  (RTSP)   │       │  (RTSP)     │       │  (WebRTC)   │
                                                        └───────────┘       └─────────────┘       └─────────────┘
```

---

## Component Details

### 1. DJI Enterprise Controller

The DJI RC Plus (or equivalent enterprise controller) runs the DJI Pilot 2
application and displays the live camera feed, telemetry overlays, and flight
controls.  The controller connects to the drone over OcuSync / O3 radio and to
the operator's laptop over USB.

The controller's Android-based OS supports the Android Debug Bridge (ADB)
protocol, which allows its screen to be mirrored to a computer.

### 2. QtScrcpy (Screen Mirroring)

QtScrcpy connects to the DJI controller over ADB and mirrors the controller
screen to a window on the operator's laptop.  It uses the scrcpy protocol to
stream raw video frames at native resolution with minimal overhead.

Key settings for low latency:

- **Max FPS:** Match the controller's display refresh rate (typically 60 fps).
- **Bit rate:** 8–16 Mbps for a high-fidelity mirror over USB.
- **Crop:** Optional — crop to the video feed area if you want to exclude the
  DJI UI chrome.

QtScrcpy runs as a desktop application on Windows, macOS, or Linux.

### 3. OBS Studio (Capture and Encoding)

OBS Studio captures the QtScrcpy window using a Window Capture source.  It
encodes the video with x264 or a hardware encoder (NVENC, QuickSync) and pushes
the result as an RTMP stream to the cloud VM.

OBS is the single point where encoding parameters are configured: resolution,
bitrate, keyframe interval, and encoder tuning.  These settings directly
affect the end-to-end latency and quality experienced by viewers.

See [obs_setup.md](obs_setup.md) for detailed configuration.

### 4. MediaMTX (Streaming Server)

MediaMTX is a zero-dependency media server that receives the RTMP ingest from
OBS and automatically converts it to RTSP and WebRTC for viewers.  It runs
inside a Docker container on the Google Cloud VM.

Protocol mapping:

| Direction | Protocol | Port | Usage |
|-----------|----------|------|-------|
| Ingest | RTMP | 1935 | OBS pushes here |
| Playback | RTSP | 8554 | VLC, ffplay, GStreamer |
| Playback | WebRTC | 8889 | Browsers (lowest latency) |
| Management | HTTP API | 9997 | Path listing, metrics |

MediaMTX uses the `all_others` wildcard path, which means any stream key
published by OBS is accepted automatically without pre-registration in the
MediaMTX config.  The backend API is the system of record for which stream
keys are valid.

### 5. FastAPI Backend

The backend is a Python FastAPI service that manages the lifecycle of drone
streams.  It generates cryptographically random stream keys, constructs ingest
and playback URLs using the VM's public IP, and stores stream metadata in
memory.

Core responsibilities:

- **Create stream** — generate a key and return OBS ingest + viewer playback URLs.
- **List streams** — return all active streams.
- **Delete stream** — remove a stream from the active set.
- **Health check** — confirm the service is running.

The backend does not proxy video traffic.  It is a control-plane service that
tells OBS where to push and tells viewers where to connect.

See [api_reference.md](api_reference.md) for endpoint documentation.

### 6. Google Cloud Infrastructure

The platform runs on a single Compute Engine VM provisioned by Terraform.
The VM uses an `e2-standard-4` machine type (4 vCPUs, 16 GB RAM) with an SSD
boot disk.

Terraform creates:

- The Compute Engine instance with a startup script that installs Docker and
  launches the containers.
- Firewall rules that open ports 1935, 8554, 8889, 8000, and 22.

The startup script auto-detects the VM's external IP from the GCE metadata
service and injects it into the backend's environment.

See [deployment_guide.md](deployment_guide.md) for step-by-step deployment.

### 7. Monitoring Stack

Prometheus and Grafana run alongside the application containers and provide
real-time visibility into the platform's health.

| Service | Purpose |
|---------|---------|
| Prometheus | Scrapes and stores time-series metrics |
| Grafana | Visualizes metrics in dashboards |
| Node Exporter | Exposes VM hardware and OS metrics |
| cAdvisor | Exposes per-container resource usage |

Prometheus scrapes metrics from Node Exporter, cAdvisor, the MediaMTX API,
and the backend health endpoint.  Grafana is pre-provisioned with the
Prometheus datasource and an AeroStream overview dashboard.

---

## Data Flow Summary

1. The DJI drone sends video + telemetry to the DJI controller over radio.
2. The controller renders the pilot display on its screen.
3. QtScrcpy mirrors the controller screen to the operator's laptop over USB.
4. OBS captures the QtScrcpy window and encodes it to H.264.
5. OBS pushes the encoded stream via RTMP to `rtmp://VM_IP/live/STREAM_KEY`.
6. MediaMTX receives the RTMP stream and creates a path.
7. MediaMTX makes the stream available over RTSP and WebRTC.
8. Viewers connect using VLC (RTSP) or a web browser (WebRTC).

---

## Port Map

| Port | Protocol | Service | Direction |
|------|----------|---------|-----------|
| 1935 | TCP | MediaMTX RTMP | Inbound (OBS) |
| 8554 | TCP | MediaMTX RTSP | Outbound (viewers) |
| 8000/udp | UDP | RTSP RTP transport | Outbound (viewers) |
| 8001/udp | UDP | RTSP RTCP control | Outbound (viewers) |
| 8889 | TCP | MediaMTX WebRTC HTTP | Outbound (viewers) |
| 8189/udp | UDP | WebRTC ICE/UDP | Outbound (viewers) |
| 8000 | TCP | FastAPI backend | Inbound (operators) |
| 9997 | TCP | MediaMTX HTTP API | Internal |
| 9090 | TCP | Prometheus | Internal / admin |
| 3000 | TCP | Grafana | Internal / admin |
| 9100 | TCP | Node Exporter | Internal |
| 8080 | TCP | cAdvisor | Internal |

---

## Design Principles

**Low latency first.** Every component and protocol choice prioritizes
minimizing the time between a frame leaving the drone camera and arriving on
a viewer's screen.  WebRTC is the primary viewer protocol because it delivers
sub-second latency.  HLS is disabled to avoid segment buffering.

**Simple deployment.** The entire platform runs on a single VM with Docker
Compose.  Terraform provisions the infrastructure in one command.

**Separation of concerns.** The backend manages stream metadata.  MediaMTX
handles video transport.  Monitoring is isolated in its own Compose stack.
Each component can be updated, scaled, or replaced independently.

**Security through randomness.** Stream keys are generated with Python's
`secrets` module (cryptographically secure random bytes).  Knowing a stream
ID does not reveal the stream key.
