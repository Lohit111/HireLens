"""FastAPI application for HireLens recruitment platform."""

import logging
from contextlib import asynccontextmanager

from dotenv import load_dotenv
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

load_dotenv()

from models.database import init_db, dispose_engine
from services.firebase_config import initialize_firebase
from api.users import router as users_router
from api.jobs import router as jobs_router
from api.interviews import router as interviews_router
from api.matcher import router as matcher_router
from api.background import router as background_router
from api.autofill import router as autofill_router
from services.auto_fill_agent.runner import autofill_runtime
from services.discovery_agent.background import background_workers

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
    
    # Initialize Firebase
    firebase_ready = initialize_firebase()
    if firebase_ready:
        logger.info("Firebase Cloud Messaging initialized")
    else:
        logger.warning(
            "Firebase Cloud Messaging not configured. "
            "Notifications will not be sent. "
            "Set FIREBASE_SERVICE_ACCOUNT_KEY_PATH environment variable to enable."
        )

    try:
        async with background_workers(), autofill_runtime(app):
            yield
    finally:
        logger.info("Shutting down HireLens backend...")
        try:
            await dispose_engine()
        except Exception as e:
            logger.error(f"Error during shutdown: {e}")


# Create FastAPI application
app = FastAPI(
    title="HireLens Backend",
    description="AI-powered recruitment and interview screening platform",
    version="0.1.0",
    lifespan=lifespan,
)

# Add CORS middleware
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # Update in production with specific origins
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Include route modules
app.include_router(users_router)
app.include_router(jobs_router)
app.include_router(interviews_router)
app.include_router(matcher_router)
app.include_router(background_router)
app.include_router(autofill_router)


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

