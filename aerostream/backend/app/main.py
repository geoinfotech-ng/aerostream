"""
AeroStream Backend — FastAPI application factory.

Start locally with:
    uvicorn app.main:app --reload
"""

from __future__ import annotations

from contextlib import asynccontextmanager

from fastapi import FastAPI

from app.api.routes_health import router as health_router
from app.api.routes_streams import router as streams_router
from app.config import get_settings
from app.utils.logger import setup_logging


@asynccontextmanager
async def lifespan(application: FastAPI):
    """Run start-up and shutdown logic."""
    settings = get_settings()
    setup_logging(settings.log_level)

    import logging
    logger = logging.getLogger(__name__)
    logger.info(
        "%s v%s starting — VM_IP=%s",
        settings.app_name,
        settings.app_version,
        settings.vm_ip,
    )
    yield
    logger.info("Shutting down")


def create_app() -> FastAPI:
    settings = get_settings()
    application = FastAPI(
        title=settings.app_name,
        version=settings.app_version,
        lifespan=lifespan,
    )
    application.include_router(health_router)
    application.include_router(streams_router)
    return application


app = create_app()
