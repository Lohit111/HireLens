"""FastAPI application for HireLens recruitment platform."""

import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI

from models.database import init_db, dispose_engine

# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Lifespan context manager for FastAPI application.
    
    Handles startup initialization and shutdown cleanup.
    """
    # Startup
    logger.info("Initializing HireLens backend...")
    try:
        await init_db()
        logger.info("Database initialized successfully")
    except Exception as e:
        logger.error(f"Failed to initialize database: {e}")
        raise

    yield

    # Shutdown
    logger.info("Shutting down HireLens backend...")
    try:
        await dispose_engine()
        logger.info("Database engine disposed successfully")
    except Exception as e:
        logger.error(f"Error during shutdown: {e}")


# Create FastAPI application
app = FastAPI(
    title="HireLens Backend",
    description="AI-powered recruitment and interview screening platform",
    version="0.1.0",
    lifespan=lifespan,
)


@app.get("/health")
async def health_check() -> dict:
    """Health check endpoint.
    
    Returns:
        dict: Status of the application.
    """
    return {"status": "ok", "service": "hirelens-backend"}


if __name__ == "__main__":
    import uvicorn

    uvicorn.run(
        "main:app",
        host="0.0.0.0",
        port=8000,
        reload=True,
    )
