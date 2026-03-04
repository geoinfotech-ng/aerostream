"""
AeroStream backend configuration.

All tuneable settings are loaded from environment variables
with sensible defaults for local development.
"""

from functools import lru_cache
from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    # ── General ──────────────────────────────────────────────
    app_name: str = "AeroStream Backend"
    app_version: str = "0.1.0"
    debug: bool = False
    log_level: str = "INFO"

    # ── Networking ───────────────────────────────────────────
    host: str = "0.0.0.0"
    port: int = 8000

    # ── Streaming server (MediaMTX) ─────────────────────────
    vm_ip: str = "127.0.0.1"
    rtmp_port: int = 1935
    rtsp_port: int = 8554
    webrtc_port: int = 8889

    # ── Stream-key generation ────────────────────────────────
    stream_key_length: int = 16  # bytes of randomness (hex-encoded → 32 chars)

    model_config = {"env_file": ".env", "env_file_encoding": "utf-8"}


@lru_cache
def get_settings() -> Settings:
    return Settings()
