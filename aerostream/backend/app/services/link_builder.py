"""
Build ingest and playback URLs from the current configuration.
"""

from app.config import get_settings


def rtmp_ingest_url(stream_key: str) -> str:
    s = get_settings()
    return f"rtmp://{s.vm_ip}:{s.rtmp_port}/live/{stream_key}"


def rtsp_playback_url(stream_key: str) -> str:
    s = get_settings()
    return f"rtsp://{s.vm_ip}:{s.rtsp_port}/{stream_key}"


def webrtc_playback_url(stream_key: str) -> str:
    s = get_settings()
    return f"http://{s.vm_ip}:{s.webrtc_port}/{stream_key}"
