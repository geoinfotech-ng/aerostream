# Streaming Workflow

This document traces the complete video pipeline from the DJI drone's camera
sensor to a remote viewer's screen.

---

## Pipeline Overview

```
┌───────┐  radio  ┌────────────┐  USB/ADB  ┌──────────┐  window  ┌─────────┐  RTMP   ┌──────────┐  RTSP/WebRTC  ┌────────┐
│ Drone │────────▶│ Controller │──────────▶│ QtScrcpy │────────▶│  OBS    │───────▶│ MediaMTX │──────────────▶│ Viewer │
│       │         │ (DJI RC+)  │           │ (mirror) │  capture │ Studio  │ :1935  │ (cloud)  │               │        │
└───────┘         └────────────┘           └──────────┘         └─────────┘        └──────────┘               └────────┘
```

---

## Stage 1 — Drone to Controller

The DJI enterprise drone (e.g. Matrice 350 RTK, Matrice 30 series) captures
video from its gimbal camera and transmits it to the DJI RC Plus controller
over DJI's proprietary radio link (OcuSync 3 Enterprise or O3 Enterprise).

This link operates at up to 15 km range with automatic frequency hopping.
Video arrives at the controller with roughly 100–200 ms of radio latency
depending on distance and interference.

**What you control:** Nothing at this stage — the radio link is managed
entirely by DJI firmware.

---

## Stage 2 — Controller Screen Mirroring

The DJI RC Plus runs Android and renders the DJI Pilot 2 application on its
built-in display.  This display shows the live camera feed, map overlays,
telemetry data, and flight controls.

QtScrcpy connects to the controller over USB using the Android Debug Bridge
(ADB) protocol.  It captures the controller's framebuffer and streams it to a
window on the operator's laptop.

### Setup

1. Enable USB debugging on the DJI controller (Settings → Developer Options).
2. Connect the controller to the laptop with a USB cable.
3. Launch QtScrcpy and select the controller device.
4. Adjust mirroring settings:
   - **Max Size:** Leave at native resolution or cap at 1920 for performance.
   - **Bit Rate:** 8–16 Mbps over USB is typical.
   - **Max FPS:** 60 fps matches the controller display.
   - **Lock Orientation:** Landscape.

**Latency added:** Approximately 5–15 ms for USB transport and decoding.

---

## Stage 3 — OBS Capture and Encoding

OBS Studio captures the QtScrcpy window and encodes it into an H.264 video
stream suitable for network transport.

### Capture

Add a **Window Capture** source in OBS and select the QtScrcpy window.  If
the QtScrcpy window title changes between sessions, use a **Display Capture**
source with a crop filter instead.

### Encoding

OBS encodes the captured frames using x264 (software) or a hardware encoder
(NVENC for NVIDIA GPUs, QuickSync for Intel, AMF for AMD).

Recommended settings for low latency:

| Setting | Value | Reason |
|---------|-------|--------|
| Encoder | x264 or NVENC | NVENC has lower encode latency |
| Rate Control | CBR | Constant bitrate prevents buffering spikes |
| Bitrate | 2500–6000 kbps | Balance between quality and bandwidth |
| Keyframe Interval | 1 second | Viewers can start playback within 1 s |
| CPU Preset (x264) | veryfast | Minimizes encode time |
| Tune | zerolatency | Disables B-frames and look-ahead |
| Profile | baseline | Fastest decode, widest compatibility |

**Latency added:** 30–80 ms depending on encoder and preset.

### RTMP Push

OBS pushes the encoded stream to the cloud VM over RTMP:

```
Server:     rtmp://VM_IP/live
Stream Key: STREAM_KEY
```

RTMP uses TCP, so there is no packet loss, but there is a cost: TCP
retransmissions add jitter under poor network conditions.

**Latency added:** Network RTT to the cloud VM (typically 20–80 ms depending
on geographic distance).

---

## Stage 4 — MediaMTX Ingest and Distribution

MediaMTX runs on the Google Cloud VM and listens for RTMP connections on port
1935.  When OBS connects and starts publishing to `/live/STREAM_KEY`, MediaMTX
automatically creates a path and begins accepting viewer connections.

MediaMTX performs protocol conversion transparently:

| Viewer Protocol | URL | Typical Latency |
|-----------------|-----|-----------------|
| RTSP | `rtsp://VM_IP:8554/live/STREAM_KEY` | 0.5–2 s |
| WebRTC | `http://VM_IP:8889/live/STREAM_KEY` | 0.2–0.8 s |

No transcoding occurs — MediaMTX remuxes the H.264 stream from RTMP into
RTSP and WebRTC containers without re-encoding.  This keeps CPU usage low
and adds negligible latency.

**Latency added:** < 50 ms for remuxing and WebRTC negotiation.

---

## Stage 5 — Viewer Playback

### RTSP Viewers

RTSP is best for control-room setups where VLC or ffplay runs on a local
machine.  RTSP supports both TCP and UDP transport; UDP gives lower latency
on clean networks while TCP is more reliable through firewalls.

```bash
# Lowest latency with ffplay
ffplay -fflags nobuffer -flags low_delay -rtsp_transport tcp \
  rtsp://VM_IP:8554/live/STREAM_KEY

# VLC
vlc rtsp://VM_IP:8554/live/STREAM_KEY
```

VLC adds its own jitter buffer (typically 300–1000 ms).  Reduce it in
VLC preferences → Input/Codecs → Network caching to minimize delay.

### WebRTC Viewers

WebRTC provides the lowest viewer-side latency.  MediaMTX serves a built-in
player page at `http://VM_IP:8889/live/STREAM_KEY` that any modern browser
can open.

The WebRTC handshake uses STUN (configured to `stun.l.google.com:19302`)
to handle NAT traversal.  Media flows over UDP using ICE candidates
negotiated during the WHEP exchange.

For custom integrations, the WHEP endpoint is:

```
POST http://VM_IP:8889/live/STREAM_KEY/whep
```

---

## End-to-End Latency Budget

| Stage | Component | Typical Latency |
|-------|-----------|-----------------|
| 1 | Drone → Controller (radio) | 100–200 ms |
| 2 | Controller → QtScrcpy (USB/ADB) | 5–15 ms |
| 3 | QtScrcpy → OBS (window capture) | 5–15 ms |
| 3 | OBS encoding | 30–80 ms |
| 3 | OBS → VM (network) | 20–80 ms |
| 4 | MediaMTX remux | < 50 ms |
| 5 | Viewer decode + render | 20–50 ms |
| **Total (WebRTC)** | | **~250–500 ms** |
| **Total (RTSP/VLC)** | | **~500–1500 ms** |

The dominant factor is the DJI radio link, which is outside our control.
Everything from QtScrcpy onward is optimised for minimal additional delay.

---

## Latency Optimisation Tips

1. **Use NVENC or QuickSync** in OBS — hardware encoders are 2–5× faster than
   x264 at the same quality.
2. **Set Tune to `zerolatency`** — this disables B-frames and encoder
   look-ahead buffering.
3. **Set Keyframe Interval to 1 second** — shorter intervals let new viewers
   join faster.
4. **Use WebRTC for viewers** — it delivers sub-second latency compared to
   the multi-second buffering of RTSP/VLC.
5. **Choose a GCP region close to the operator** — reducing network RTT
   between OBS and the VM directly reduces ingest latency.
6. **Use CBR rate control** — variable bitrate causes buffering spikes that
   manifest as latency jitter.
7. **Reduce VLC network caching** — if using RTSP, set VLC's network caching
   to 100–300 ms instead of the default 1000 ms.
