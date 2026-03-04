# AeroStream Streaming Server

MediaMTX-based streaming server that accepts RTMP ingest from OBS Studio and
republishes every stream over RTSP and WebRTC for low-latency viewing.

---

## Quick Start

```bash
# Build the container
docker build -t aerostream-streaming .

# Run it (host networking is simplest for UDP-heavy protocols)
docker run -d --name aerostream-streaming \
  --network host \
  aerostream-streaming
```

If you prefer explicit port mapping instead of host networking:

```bash
docker run -d --name aerostream-streaming \
  -p 1935:1935 \
  -p 8554:8554 \
  -p 8000:8000/udp \
  -p 8001:8001/udp \
  -p 8889:8889 \
  -p 8189:8189/udp \
  -p 9997:9997 \
  aerostream-streaming
```

---

## Port Reference

| Port | Protocol | Purpose |
|------|----------|---------|
| 1935 | TCP | RTMP ingest (OBS pushes here) |
| 8554 | TCP | RTSP playback |
| 8000 | UDP | RTSP RTP media transport |
| 8001 | UDP | RTSP RTCP control |
| 8889 | TCP | WebRTC HTTP (WHEP + built-in player) |
| 8189 | UDP | WebRTC ICE/UDP media transport |
| 9997 | TCP | MediaMTX HTTP API |

---

## Pushing a Stream from OBS Studio

### Step 1 — Open OBS Settings

Go to **Settings → Stream** and configure:

| Field | Value |
|-------|-------|
| Service | Custom... |
| Server | `rtmp://VM_IP/live` |
| Stream Key | The key returned by the AeroStream backend API (e.g. `k39skf29sk`) |

Replace `VM_IP` with the public IP of your Google Cloud VM.

### Step 2 — Recommended Output Settings

Go to **Settings → Output → Streaming**:

| Setting | Recommended Value | Notes |
|---------|-------------------|-------|
| Encoder | x264 or NVENC | Hardware encoding reduces CPU load |
| Rate Control | CBR | Constant bitrate is best for live streaming |
| Bitrate | 2500–6000 kbps | Higher = better quality, more bandwidth |
| Keyframe Interval | 1 s | Shorter interval reduces join latency |
| CPU Preset (x264) | veryfast | Good balance of quality vs. CPU usage |
| Tune | zerolatency | Removes encoder buffering |
| Profile | baseline or main | Widest device compatibility |

### Step 3 — Start Streaming

Click **Start Streaming**. OBS will publish to:

```
rtmp://VM_IP/live/STREAM_KEY
```

MediaMTX automatically creates the path and begins accepting viewers.

---

## Viewing a Stream

### RTSP Playback (internal / LAN)

Best for control-room monitoring with VLC or ffplay.

```bash
# VLC
vlc rtsp://VM_IP:8554/live/STREAM_KEY

# ffplay (lowest overhead)
ffplay -fflags nobuffer -flags low_delay -rtsp_transport tcp \
  rtsp://VM_IP:8554/live/STREAM_KEY
```

### WebRTC Playback (lowest latency — browser)

Open a browser and navigate to:

```
http://VM_IP:8889/live/STREAM_KEY
```

MediaMTX serves a built-in player page at that URL. Sub-second latency
is typical over WebRTC.

For programmatic integration, the WHEP endpoint is:

```
POST http://VM_IP:8889/live/STREAM_KEY/whep
```

---

## Verifying the Server

### Health Check via API

```bash
curl http://VM_IP:9997/v3/paths/list
```

Returns a JSON list of all active paths and their state.

### Check a Specific Path

```bash
curl http://VM_IP:9997/v3/paths/get/live/STREAM_KEY
```

---

## How It Works

```
┌──────────────┐    RTMP     ┌──────────────┐    RTSP     ┌──────────────┐
│  OBS Studio  │────────────▶│   MediaMTX    │────────────▶│  VLC / ffplay│
│  (laptop)    │  :1935      │  (cloud VM)   │  :8554      │  (viewer)    │
└──────────────┘             │               │             └──────────────┘
                             │               │    WebRTC   ┌──────────────┐
                             │               │────────────▶│   Browser    │
                             │               │  :8889      │  (viewer)    │
                             └──────────────┘             └──────────────┘
```

1. **OBS** captures the QtScrcpy-mirrored DJI controller screen.
2. **OBS** pushes an RTMP stream to `rtmp://VM_IP/live/STREAM_KEY`.
3. **MediaMTX** receives the RTMP stream and automatically creates the path.
4. **Viewers** connect via RTSP or WebRTC — MediaMTX handles the protocol
   conversion transparently.

---

## Configuration

All streaming behaviour is defined in `mediamtx.yml`. Key settings:

- **`rtmpAddress: :1935`** — RTMP listen port.
- **`rtspAddress: :8554`** — RTSP listen port.
- **`webrtcAddress: :8889`** — WebRTC HTTP listen port.
- **`paths: all_others:`** — Wildcard that auto-creates paths on first publish.
- **`hls: no`** — HLS is disabled to avoid unnecessary segment latency.

To apply changes, rebuild the container or mount an updated `mediamtx.yml`:

```bash
docker run -d --network host \
  -v $(pwd)/mediamtx.yml:/mediamtx.yml \
  aerostream-streaming
```

MediaMTX also supports overriding any config value via environment variables.
The variable name is the YAML key in uppercase with `MTX_` prefix. For example:

```bash
docker run -d --network host \
  -e MTX_LOGLEVEL=debug \
  aerostream-streaming
```
