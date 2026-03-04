# Troubleshooting

Diagnosis and resolution steps for the most common AeroStream issues.

---

## OBS Cannot Connect to RTMP

**Symptoms:** OBS shows "Disconnected" or "Failed to connect to server" in the
status bar.  The stream never goes live.

### Check 1 — Verify the server URL format

The correct format is:

```
Server:     rtmp://VM_IP/live
Stream Key: STREAM_KEY
```

Common mistakes:

| Wrong | Correct |
|-------|---------|
| `rtmp://VM_IP/live/STREAM_KEY` (all in Server) | Split between Server and Stream Key fields |
| `rtmp://VM_IP:1935/live/` (trailing slash) | `rtmp://VM_IP/live` |
| `rtmp://VM_IP` (missing path) | `rtmp://VM_IP/live` |

### Check 2 — Confirm the VM is running

```bash
gcloud compute instances describe aerostream-server \
  --zone=us-central1-a --format="value(status)"
```

Should return `RUNNING`.

### Check 3 — Confirm MediaMTX is healthy

```bash
curl http://VM_IP:9997/v3/paths/list
```

If this times out, MediaMTX is either not running or the API port is blocked.

SSH into the VM and check:

```bash
docker ps | grep streaming
docker logs aerostream-streaming --tail 50
```

### Check 4 — Verify the firewall rule

```bash
gcloud compute firewall-rules list --filter="name~aerostream" --format=table
```

Confirm a rule exists allowing TCP port 1935 from `0.0.0.0/0`.

If missing, create it:

```bash
gcloud compute firewall-rules create aerostream-allow-rtmp \
  --allow tcp:1935 --target-tags aerostream
```

### Check 5 — Test RTMP connectivity

From the operator's laptop:

```bash
# Test TCP connection to RTMP port
nc -zv VM_IP 1935

# Or with curl
curl -v telnet://VM_IP:1935
```

If the connection is refused, the issue is either the firewall or MediaMTX
not listening.  If the connection times out, a network firewall (corporate
VPN, ISP) may be blocking outbound port 1935.

**Workaround for blocked port 1935:** Some corporate networks block RTMP.
Options include using a VPN, switching to SRT ingest (port 8890 if enabled),
or asking your IT team to whitelist the VM IP on port 1935.

---

## RTSP Playback Not Working

**Symptoms:** VLC shows "Your input can't be opened" or spins indefinitely.
ffplay shows "Connection refused" or "No route to host."

### Check 1 — Confirm the stream is being published

```bash
curl http://VM_IP:9997/v3/paths/list
```

Look for your stream path in the `items` array.  If it's not there, OBS is
not publishing.  Go back to the RTMP troubleshooting section above.

### Check 2 — Use the correct URL format

```
rtsp://VM_IP:8554/live/STREAM_KEY
```

Include the full path including `live/`.  The stream key must match exactly
(case-sensitive).

### Check 3 — Try TCP transport

If UDP is being blocked by the viewer's network:

```bash
# ffplay with forced TCP
ffplay -rtsp_transport tcp rtsp://VM_IP:8554/live/STREAM_KEY

# VLC: Preferences → Input/Codecs → RTP over RTSP (TCP)
```

### Check 4 — Verify firewall rules

RTSP requires port 8554 (TCP).  If using UDP transport, ports 8000 and 8001
(UDP) must also be open.

```bash
gcloud compute firewall-rules list --filter="name~rtsp" --format=table
```

### Check 5 — Check for codec compatibility

MediaMTX remuxes without transcoding.  If OBS is encoding with a codec the
viewer doesn't support (e.g. HEVC to an older VLC), playback will fail.

Ensure OBS is using **H.264** (not HEVC/H.265) for maximum compatibility.

---

## WebRTC Playback Not Loading

**Symptoms:** The browser shows a blank page or a spinning loader at
`http://VM_IP:8889/live/STREAM_KEY`.

### Check 1 — Use HTTP, not HTTPS

The default MediaMTX WebRTC endpoint uses plain HTTP:

```
http://VM_IP:8889/live/STREAM_KEY
```

If you try `https://`, the connection will fail because MediaMTX does not
serve TLS by default.

### Check 2 — Confirm the stream is live

```bash
curl http://VM_IP:9997/v3/paths/list
```

WebRTC cannot play a stream that nobody is publishing.

### Check 3 — Check ICE/UDP connectivity

WebRTC media flows over UDP port 8189.  If this port is blocked, the browser
can complete the WHEP handshake (HTTP) but no video frames arrive.

Verify the firewall rule:

```bash
gcloud compute firewall-rules list --filter="name~webrtc" --format=table
```

Confirm both TCP 8889 and UDP 8189 are allowed.

### Check 4 — Check the browser console

Open the browser developer tools (F12) → Console.  Look for errors like:

- `ICE connection failed` — UDP port 8189 is blocked.
- `DTLS handshake failed` — possible network interference.
- `404 Not Found` — stream path doesn't exist.

### Check 5 — STUN server reachability

MediaMTX is configured to use `stun:stun.l.google.com:19302`.  If the VM
cannot reach this STUN server (e.g. in a restricted VPC), WebRTC negotiation
will fail.

Test from the VM:

```bash
# Install stun-client if needed
sudo apt-get install -y stun-client
stun stun.l.google.com 19302
```

### Check 6 — Symmetric NAT

If the viewer is behind a symmetric NAT (common in corporate networks),
STUN alone may not work.  You would need to configure a TURN server in
`mediamtx.yml`:

```yaml
webrtcICEServers:
  - url: stun:stun.l.google.com:19302
  - url: turn:YOUR_TURN_SERVER:3478
    username: "user"
    password: "pass"
```

---

## Firewall Issues on GCP

**Symptoms:** Services work when accessed from the VM itself (localhost) but
are unreachable from the internet.

### Diagnosis

List all AeroStream firewall rules:

```bash
gcloud compute firewall-rules list --filter="name~aerostream" --format=table
```

Expected rules:

| Name | Ports | Direction |
|------|-------|-----------|
| aerostream-server-allow-rtmp | tcp:1935 | INGRESS |
| aerostream-server-allow-rtsp | tcp:8554, udp:8000-8001 | INGRESS |
| aerostream-server-allow-webrtc | tcp:8889, udp:8189 | INGRESS |
| aerostream-server-allow-api | tcp:8000 | INGRESS |
| aerostream-server-allow-ssh | tcp:22 | INGRESS |

### Common Issues

**Network tags mismatch.** Firewall rules target VMs by tag.  Verify the VM
has the `aerostream` tag:

```bash
gcloud compute instances describe aerostream-server \
  --zone=us-central1-a --format="value(tags.items)"
```

If the tag is missing, add it:

```bash
gcloud compute instances add-tags aerostream-server \
  --zone=us-central1-a --tags=aerostream
```

**VPC firewall priority.** If you have a higher-priority deny rule in the VPC,
it will override the allow rules.  Check:

```bash
gcloud compute firewall-rules list --sort-by=priority --format=table
```

Rules with lower priority numbers take precedence.

**OS-level firewall.** Ubuntu 22.04 does not enable `ufw` by default, but if
someone has enabled it:

```bash
sudo ufw status
```

If active, allow the required ports:

```bash
sudo ufw allow 1935/tcp
sudo ufw allow 8554/tcp
sudo ufw allow 8000:8001/udp
sudo ufw allow 8889/tcp
sudo ufw allow 8189/udp
sudo ufw allow 8000/tcp
```

---

## High Latency

**Symptoms:** The stream works but there is a noticeable delay (several
seconds) between the real-world action and what the viewer sees.

### Check 1 — OBS encoder settings

The most common cause of high latency is incorrect OBS configuration.

Verify these critical settings:

| Setting | Required Value |
|---------|---------------|
| Tune (x264) | `zerolatency` |
| Max B-frames (NVENC) | `0` |
| Keyframe Interval | `1` second |
| Rate Control | `CBR` |
| CPU Preset (x264) | `veryfast` or faster |

If Tune is not set to `zerolatency`, x264 enables B-frames and look-ahead
that add 100–300 ms of encode latency.

### Check 2 — Viewer-side buffering

**VLC** adds a jitter buffer (default 1000 ms).  Reduce it:

VLC → Preferences → Show All → Input/Codecs → Network caching → set to
`100` ms or `300` ms.

**ffplay** with low-latency flags:

```bash
ffplay -fflags nobuffer -flags low_delay -framedrop \
  -rtsp_transport tcp rtsp://VM_IP:8554/live/STREAM_KEY
```

**WebRTC** (browser) has minimal buffering by design.  If WebRTC latency is
high, the issue is likely on the encode or network side.

### Check 3 — Network path latency

Measure the round-trip time between the operator's laptop and the VM:

```bash
ping VM_IP
```

If RTT is above 100 ms, consider deploying the VM in a region closer to the
operator.

### Check 4 — Upload bandwidth

OBS needs stable upload bandwidth of at least 1.5× the stream bitrate.
If the operator's connection is congested, OBS will buffer frames.

Check OBS → View → Stats:

- **Dropped frames** should be 0%.
- **Output queue** should stay near 0.

If frames are dropping, reduce the bitrate or switch to a wired connection.

### Check 5 — VM resource saturation

SSH into the VM and check:

```bash
# CPU usage
top -bn1 | head -5

# Memory
free -h

# Network
iftop -n
```

If CPU is above 90%, the VM may need a larger machine type.  MediaMTX is
lightweight but cAdvisor and Docker overhead can add up.

Check Grafana dashboards at `http://VM_IP:3000` for historical trends.

### Check 6 — WebRTC ICE path

If WebRTC latency is unusually high, the media may be routing through a TURN
relay instead of a direct UDP connection.  Open the browser console and look
for ICE candidate types.  `srflx` (server-reflexive) and `host` candidates
indicate a direct path.  `relay` candidates indicate TURN is in use, which
adds latency.

---

## Containers Not Starting

**Symptoms:** `docker ps` shows containers as `Exited` or `Restarting`.

### Diagnosis

```bash
# Check container status
docker ps -a

# View logs for the failing container
docker logs aerostream-backend --tail 100
docker logs aerostream-streaming --tail 100
```

### Common Causes

**Port conflict.** If another process is using port 1935, 8554, 8889, or 8000,
the container will fail to bind.

```bash
sudo ss -tlnp | grep -E '1935|8554|8889|8000'
```

Kill the conflicting process or change the port mapping.

**Docker compose file not generated.** If the startup script failed partway
through, the `docker-compose.yml` may not exist:

```bash
ls -la /opt/aerostream/docker-compose.yml
```

If missing, re-run the startup script:

```bash
sudo bash /opt/aerostream/infrastructure/gcp/startup-script.sh
```

**Image build failure.** If the VM has no internet access (e.g. restricted
VPC), Docker cannot pull base images.  Check:

```bash
docker compose logs --tail 50
```

Look for `Error response from daemon: Get https://registry-1.docker.io/...`
errors.

---

## Backend Returns Wrong IP in URLs

**Symptoms:** The API returns URLs with `127.0.0.1` or an internal IP instead
of the public VM IP.

### Cause

The `VM_IP` environment variable is not set correctly.

### Fix

Check the current value:

```bash
docker exec aerostream-backend env | grep VM_IP
```

If it's wrong, update the `docker-compose.yml`:

```bash
# Get the correct external IP
curl -s -H "Metadata-Flavor: Google" \
  http://metadata.google.internal/computeMetadata/v1/instance/network-interfaces/0/access-configs/0/external-ip

# Edit the compose file
nano /opt/aerostream/docker-compose.yml
# Update the VM_IP value

# Restart the backend
docker compose up -d --force-recreate backend
```

---

## Stream Works Locally but Not for Remote Viewers

**Symptoms:** You can play the stream from the VM itself (`curl localhost:9997`)
but external viewers cannot connect.

This is almost always a firewall issue.  Follow the **Firewall Issues on GCP**
section above.

Quick test from your local machine:

```bash
# Test each port
nc -zv VM_IP 1935   # RTMP
nc -zv VM_IP 8554   # RTSP
nc -zv VM_IP 8889   # WebRTC
nc -zv VM_IP 8000   # API
```

Any port that times out (as opposed to "Connection refused") indicates a
firewall blocking the traffic.

---

## Getting Help

If you've worked through the relevant section above and the issue persists:

1. Collect logs:
   ```bash
   docker compose logs > /tmp/aerostream-logs.txt 2>&1
   cat /var/log/aerostream-startup.log >> /tmp/aerostream-logs.txt
   ```
2. Note the OBS version, OS, and browser version.
3. Record the exact error message.
4. Open an issue in the project repository with the logs and details.
