#!/bin/sh
set -e

CONFIG_FILE="/mediamtx.yml"

echo "============================================="
echo "  AeroStream Streaming Server"
echo "  MediaMTX starting with config: ${CONFIG_FILE}"
echo "============================================="
echo ""
echo "  RTMP ingest  :  rtmp://0.0.0.0:1935/live/{stream_key}"
echo "  RTSP playback:  rtsp://0.0.0.0:8554/live/{stream_key}"
echo "  WebRTC player:  http://0.0.0.0:8889/live/{stream_key}"
echo "  API          :  http://0.0.0.0:9997"
echo ""
echo "============================================="

exec /mediamtx "${CONFIG_FILE}"
