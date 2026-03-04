"""
Pydantic models for incoming stream requests.
"""

from pydantic import BaseModel, Field


class CreateStreamRequest(BaseModel):
    """Body sent when creating a new stream."""

    stream_id: str = Field(
        ...,
        min_length=1,
        max_length=128,
        examples=["drone_m400_01"],
        description="Human-readable identifier for the stream (e.g. drone model + unit number).",
    )
