"""
Generate cryptographically random stream keys.
"""

import secrets

from app.config import get_settings


def generate_stream_key() -> str:
    """Return a URL-safe, hex-encoded random key.

    Length (in characters) = ``stream_key_length * 2`` because each
    random byte becomes two hex digits.
    """
    settings = get_settings()
    return secrets.token_hex(settings.stream_key_length)
