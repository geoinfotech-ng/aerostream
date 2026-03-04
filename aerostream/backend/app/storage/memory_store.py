"""
Thread-safe in-memory store for stream records.

This module is intentionally simple — swap it out for a database-backed
implementation when persistence is required.
"""

from __future__ import annotations

import threading
from typing import Optional

from app.models.stream_model import Stream


class MemoryStore:
    """Dictionary-backed store guarded by a reentrant lock."""

    def __init__(self) -> None:
        self._streams: dict[str, Stream] = {}
        self._lock = threading.RLock()

    # ── CRUD ─────────────────────────────────────────────────

    def add(self, stream: Stream) -> None:
        with self._lock:
            if stream.stream_id in self._streams:
                raise KeyError(f"Stream '{stream.stream_id}' already exists")
            self._streams[stream.stream_id] = stream

    def get(self, stream_id: str) -> Optional[Stream]:
        with self._lock:
            return self._streams.get(stream_id)

    def delete(self, stream_id: str) -> bool:
        with self._lock:
            return self._streams.pop(stream_id, None) is not None

    def list_all(self) -> list[Stream]:
        with self._lock:
            return list(self._streams.values())

    def exists(self, stream_id: str) -> bool:
        with self._lock:
            return stream_id in self._streams


# Module-level singleton so every import shares the same store.
store = MemoryStore()
