"""Database configuration and session management for the job explorer."""

import os
from typing import Optional

from sqlalchemy.ext.asyncio import (
    AsyncSession,
    AsyncEngine,
    create_async_engine,
    async_sessionmaker,
)
from sqlalchemy.orm import declarative_base

# Shared declarative Base class for all ORM models
Base = declarative_base()

# Global instances
engine: Optional[AsyncEngine] = None
async_session_factory: Optional[async_sessionmaker] = None


def get_database_url() -> str:
    """Load database URL from environment variables.

    Returns:
        str: PostgreSQL async connection URL.

    Raises:
        ValueError: If DATABASE_URL is not configured.
    """
    database_url = os.getenv("DATABASE_URL")
    if not database_url:
        raise ValueError(
            "DATABASE_URL environment variable not set. "
            "Please configure your database connection in .env file."
        )
    return database_url


def create_engine_instance() -> AsyncEngine:
    """Create an async SQLAlchemy engine with connection pooling.

    Returns:
        AsyncEngine: Configured async engine for PostgreSQL.
    """
    database_url = get_database_url()

    new_engine = create_async_engine(
        database_url,
        echo=False,
        future=True,
        # Connection pool settings
        pool_size=10,
        max_overflow=20,
        # Health checks
        pool_pre_ping=True,
        # Connection timeout
        connect_args={
            "timeout": 10,
            "server_settings": {"application_name": "job_explorer"},
        },
    )

    return new_engine


async def init_db() -> None:
    global engine, async_session_factory
    engine = create_engine_instance()
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    async_session_factory = async_sessionmaker(engine, expire_on_commit=False)


async def dispose_engine() -> None:
    global engine, async_session_factory
    async_session_factory = None
    if engine is not None:
        await engine.dispose()
        engine = None
