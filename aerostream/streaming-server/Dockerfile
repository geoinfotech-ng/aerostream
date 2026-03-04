FROM bluenviron/mediamtx:latest

LABEL maintainer="AeroStream Team"
LABEL description="AeroStream Streaming Server — MediaMTX"

# Overwrite the default configuration with the AeroStream-tuned version.
COPY mediamtx.yml /mediamtx.yml

# Add the custom entrypoint.
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# ── Ports ────────────────────────────────────────────────────
# 1935  — RTMP ingest (OBS → server)
# 8554  — RTSP playback (VLC / ffplay)
# 8000  — RTSP UDP/RTP
# 8001  — RTSP UDP/RTCP
# 8889  — WebRTC HTTP (WHEP endpoint + built-in player)
# 8189  — WebRTC ICE/UDP
# 9997  — MediaMTX HTTP API
EXPOSE 1935 8554 8000/udp 8001/udp 8889 8189/udp 9997

ENTRYPOINT ["/entrypoint.sh"]
