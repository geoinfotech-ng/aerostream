"""
Stream management endpoints.

POST   /api/streams        – create a new stream
GET    /api/streams        – list all active streams
GET    /api/streams/{id}   – get a single stream
DELETE /api/streams/{id}   – delete a stream
"""

from __future__ import annotations

import logging

from fastapi import APIRouter, HTTPException, status

from app.schemas.stream_request import CreateStreamRequest
from app.schemas.stream_response import (
    DeleteStreamResponse,
    StreamListResponse,
    StreamResponse,
)
from app.services import stream_service

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/api/streams", tags=["streams"])


def _to_response(stream) -> StreamResponse:
    return StreamResponse(
        stream_id=stream.stream_id,
        stream_key=stream.stream_key,
        rtmp_ingest=stream.rtmp_ingest,
        rtsp_playback=stream.rtsp_playback,
        webrtc_playback=stream.webrtc_playback,
        status=stream.status.value,
        created_at=stream.created_at,
    )


@router.post(
    "",
    response_model=StreamResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Create a new stream",
)
def create_stream(body: CreateStreamRequest):
    try:
        stream = stream_service.create_stream(body.stream_id)
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=str(exc))
    return _to_response(stream)


@router.get(
    "",
    response_model=StreamListResponse,
    summary="List all active streams",
)
def list_streams():
    streams = stream_service.list_streams()
    return StreamListResponse(
        count=len(streams),
        streams=[_to_response(s) for s in streams],
    )


@router.get(
    "/{stream_id}",
    response_model=StreamResponse,
    summary="Get stream details",
)
def get_stream(stream_id: str):
    stream = stream_service.get_stream(stream_id)
    if stream is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Stream '{stream_id}' not found",
        )
    return _to_response(stream)


@router.delete(
    "/{stream_id}",
    response_model=DeleteStreamResponse,
    summary="Delete a stream",
)
def delete_stream(stream_id: str):
    deleted = stream_service.delete_stream(stream_id)
    if not deleted:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Stream '{stream_id}' not found",
        )
    return DeleteStreamResponse(stream_id=stream_id, deleted=True)
