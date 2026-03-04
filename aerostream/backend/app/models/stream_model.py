"""
Domain model representing a single drone stream.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime, timezone
from enum import Enum


class StreamStatus(str, Enum):
    ACTIVE = "active"
    INACTIVE = "inactive"


@dataclass
class Stream:
    stream_id: str
    stream_key: str
    rtmp_ingest: str
    rtsp_playback: str
    webrtc_playback: str
    status: StreamStatus = StreamStatus.ACTIVE
    created_at: datetime = field(default_factory=lambda: datetime.now(timezone.utc))
