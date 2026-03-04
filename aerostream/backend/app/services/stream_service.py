"""
High-level stream management operations.

This module coordinates key generation, link building, and persistence.
"""

from __future__ import annotations

import logging
from typing import Optional

from app.models.stream_model import Stream
from app.services.key_generator import generate_stream_key
from app.services.link_builder import (
    rtmp_ingest_url,
    rtsp_playback_url,
    webrtc_playback_url,
)
from app.storage.memory_store import store

logger = logging.getLogger(__name__)


def create_stream(stream_id: str) -> Stream:
    """Create a new stream, generate its key, and persist it."""
    if store.exists(stream_id):
        raise ValueError(f"Stream '{stream_id}' already exists")

    key = generate_stream_key()

    stream = Stream(
        stream_id=stream_id,
        stream_key=key,
        rtmp_ingest=rtmp_ingest_url(key),
        rtsp_playback=rtsp_playback_url(key),
        webrtc_playback=webrtc_playback_url(key),
    )

    store.add(stream)
    logger.info("Stream created: %s (key=%s…)", stream_id, key[:8])
    return stream


def get_stream(stream_id: str) -> Optional[Stream]:
    """Return a single stream or ``None``."""
    return store.get(stream_id)


def delete_stream(stream_id: str) -> bool:
    """Delete a stream and return whether it existed."""
    deleted = store.delete(stream_id)
    if deleted:
        logger.info("Stream deleted: %s", stream_id)
    return deleted


def list_streams() -> list[Stream]:
    """Return every active stream."""
    return store.list_all()
