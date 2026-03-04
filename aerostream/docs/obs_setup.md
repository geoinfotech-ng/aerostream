# OBS Studio Setup Guide

Step-by-step instructions for configuring OBS Studio to capture the
DJI controller screen (via QtScrcpy) and push a low-latency RTMP stream
to the AeroStream cloud server.

---

## Prerequisites

- OBS Studio 30.x or later — https://obsproject.com
- QtScrcpy already mirroring the DJI controller screen to a window.
- A stream created through the AeroStream backend API (you need the
  `rtmp_ingest` URL and `stream_key`).

---

## Step 1 — Add a Video Source

1. Open OBS Studio.
2. In the **Sources** panel, click **+** → **Window Capture**.
3. Name it `DJI Controller` and click OK.
4. In the properties dialog:
   - **Window:** Select the QtScrcpy window.
   - **Capture Method:** Automatic (or Windows Graphics Capture on Win 10+).
   - **Capture Cursor:** Uncheck — you don't want the mouse cursor in the
     stream.
5. Click OK.

If the QtScrcpy window name changes between sessions, use **Display Capture**
instead and add a crop filter to isolate the QtScrcpy area.

### Canvas and Output Resolution

Go to **Settings → Video**:

| Setting | Recommended |
|---------|-------------|
| Base (Canvas) Resolution | Match QtScrcpy window (e.g. 1920×1080) |
| Output (Scaled) Resolution | 1920×1080 or 1280×720 |
| FPS | 30 or 60 |

Use 1280×720 at 30 fps if bandwidth is limited.  Use 1920×1080 at 60 fps on
fast connections for the best viewer experience.

---

## Step 2 — Configure the Stream

Go to **Settings → Stream**:

| Field | Value |
|-------|-------|
| Service | **Custom...** |
| Server | `rtmp://VM_IP/live` |
| Stream Key | The key from the backend API (e.g. `k39skf29sk`) |

Replace `VM_IP` with the public IP of your Google Cloud VM.  You can retrieve
it with:

```bash
# From Terraform
cd infrastructure/terraform && terraform output vm_external_ip

# Or from the API
curl http://VM_IP:8000/api/streams
```

The full RTMP URL that OBS constructs is:

```
rtmp://VM_IP/live/STREAM_KEY
```

---

## Step 3 — Configure the Encoder

Go to **Settings → Output**.  Set **Output Mode** to **Advanced**, then
select the **Streaming** tab.

### Option A — x264 (Software Encoder)

| Setting | Value | Notes |
|---------|-------|-------|
| Encoder | x264 | Available on all hardware |
| Rate Control | CBR | Constant bitrate for stable streaming |
| Bitrate | 2500–4000 kbps | 2500 for 720p, 4000 for 1080p |
| Keyframe Interval | 1 s | Minimum viewer join time |
| CPU Usage Preset | veryfast | Low encode latency |
| Profile | baseline | Fastest decode |
| Tune | zerolatency | **Critical** — disables B-frames and look-ahead |

### Option B — NVENC (NVIDIA Hardware Encoder)

| Setting | Value | Notes |
|---------|-------|-------|
| Encoder | NVIDIA NVENC H.264 | Requires NVIDIA GPU |
| Rate Control | CBR | Stable bitrate |
| Bitrate | 3000–6000 kbps | Hardware can handle higher bitrates |
| Keyframe Interval | 1 s | |
| Preset | Low Latency Quality | Optimised for real-time |
| Profile | baseline | |
| Look-ahead | Unchecked | Reduces encode latency |
| Psycho Visual Tuning | Unchecked | Saves GPU cycles |
| Max B-frames | 0 | Eliminates B-frame decode delay |

### Option C — QuickSync (Intel Hardware Encoder)

| Setting | Value |
|---------|-------|
| Encoder | QuickSync H.264 |
| Target Usage | speed |
| Bitrate | 3000–5000 kbps |
| Keyframe Interval | 1 s |
| Profile | baseline |
| Latency | low |

---

## Step 4 — Audio Settings

If you need to include audio (e.g. radio communications):

Go to **Settings → Audio**:

| Setting | Value |
|---------|-------|
| Sample Rate | 48 kHz |
| Channels | Stereo |

In the Audio Mixer panel, add the relevant audio input.  If audio is not
needed, mute all audio sources — this slightly reduces bitrate overhead.

---

## Step 5 — Advanced Low-Latency Settings

Go to **Settings → Advanced**:

| Setting | Value | Notes |
|---------|-------|-------|
| Network → Dynamically change bitrate | Checked | Prevents buffering on congested links |
| Network → Enable new networking code | Checked | Better RTMP transport |

Go to **Settings → Output → Streaming**:

Ensure the **Encoder** settings match the table above and that **Tune** is
set to `zerolatency` (x264) or **Max B-frames** is `0` (NVENC/QuickSync).

---

## Step 6 — Start Streaming

1. Click **Start Streaming** in the main OBS window.
2. The status bar at the bottom should show:
   - **LIVE** indicator (green).
   - Bitrate reading close to your target.
   - Dropped frames at 0%.
3. Verify on the server:
   ```bash
   curl http://VM_IP:9997/v3/paths/list
   ```
   The response should include your stream path under `items`.

---

## Verifying the Stream

### From a Browser (WebRTC)

Open:

```
http://VM_IP:8889/live/STREAM_KEY
```

You should see the live controller display with sub-second latency.

### From VLC (RTSP)

```bash
vlc rtsp://VM_IP:8554/live/STREAM_KEY
```

### From ffplay (RTSP, lowest overhead)

```bash
ffplay -fflags nobuffer -flags low_delay -rtsp_transport tcp \
  rtsp://VM_IP:8554/live/STREAM_KEY
```

---

## Bitrate Guidelines

| Resolution | Frame Rate | Recommended Bitrate | Bandwidth Required |
|------------|------------|---------------------|--------------------|
| 1280×720 | 30 fps | 2500 kbps | ~3 Mbps upload |
| 1280×720 | 60 fps | 3500 kbps | ~4 Mbps upload |
| 1920×1080 | 30 fps | 4000 kbps | ~5 Mbps upload |
| 1920×1080 | 60 fps | 6000 kbps | ~7 Mbps upload |

These are CBR targets.  Your actual upload bandwidth should be at least 1.5×
the stream bitrate to absorb network jitter without dropping frames.

---

## Common Mistakes

**Forgetting `zerolatency` tune.** Without it, x264 enables B-frames and
look-ahead buffering that add 100–300 ms of encode latency.

**Keyframe interval too high.** The default in OBS is 0 (auto), which can
produce intervals of 5–10 seconds.  New viewers must wait for a keyframe
before they see video.  Set it explicitly to 1 second.

**Using VBR rate control.** Variable bitrate produces bursts that can
overwhelm the upload link and cause OBS to buffer frames.  CBR provides a
predictable, steady bitrate.

**Wrong server URL format.** The server field in OBS should be
`rtmp://VM_IP/live` (no trailing slash, no stream key).  The stream key goes
in the separate Stream Key field.
