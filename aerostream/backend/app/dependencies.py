"""
FastAPI dependency callables.

Currently thin wrappers; these exist so we can later swap in
database sessions, auth contexts, etc. without changing route code.
"""

from app.config import Settings, get_settings


def get_app_settings() -> Settings:
    return get_settings()
