"""
Pydantic models for outgoing stream responses.
"""

from __future__ import annotations

from datetime import datetime

from pydantic import BaseModel


class StreamResponse(BaseModel):
    """Returned after creating or fetching a stream."""

    stream_id: str
    stream_key: str
    rtmp_ingest: str
    rtsp_playback: str
    webrtc_playback: str
    status: str
    created_at: datetime


class StreamListResponse(BaseModel):
    """Wrapper for listing multiple streams."""

    count: int
    streams: list[StreamResponse]


class DeleteStreamResponse(BaseModel):
    """Confirmation of stream deletion."""

    stream_id: str
    deleted: bool
