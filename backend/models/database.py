"""Database configuration and session management for HireLens."""

import os
from typing import AsyncGenerator, Optional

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
            "server_settings": {"application_name": "hirelens"},
        },
    )
    
    return new_engine


async def get_db() -> AsyncGenerator[AsyncSession, None]:
    """Dependency injection for database sessions in FastAPI endpoints.
    
    Yields:
        AsyncSession: A database session for the request lifetime.
        
    Example:
        @app.get("/users")
        async def get_users(db: AsyncSession = Depends(get_db)):
            # Use db session
            pass
    """
    global async_session_factory
    if async_session_factory is None:
        raise RuntimeError(
            "Database engine not initialized. "
            "Make sure DATABASE_URL is set and init_db() was called."
        )
    
    async with async_session_factory() as session:
        try:
            yield session
        finally:
            await session.close()


async def init_db() -> None:
    """Initialize database tables by creating all tables defined in Base metadata.
    
    This should be called during application startup or in a database initialization script.
    It will create tables that don't exist without dropping existing tables.
    
    Example:
        asyncio.run(init_db())
    """
    global engine, async_session_factory
    
    if engine is None:
        engine = create_engine_instance()
    
    if async_session_factory is None:
        async_session_factory = async_sessionmaker(
            engine,
            class_=AsyncSession,
            expire_on_commit=False,
            future=True,
        )
    
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
        # create_all leaves existing tables unchanged.
        await conn.exec_driver_sql(
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS additional_info TEXT"
        )
        # Upgrade the original UUID/link table once, in this same transaction.
        await conn.exec_driver_sql("""
            DO $$
            BEGIN
                IF EXISTS (SELECT 1 FROM pg_attribute
                           WHERE attrelid = 'external_jobs'::regclass
                             AND attname = 'id' AND NOT attisdropped) THEN
                    ALTER TABLE external_jobs
                        ADD COLUMN IF NOT EXISTS description text NOT NULL DEFAULT '',
                        ADD COLUMN IF NOT EXISTS posted_on timestamptz NOT NULL DEFAULT now(),
                        ADD COLUMN IF NOT EXISTS other_blob jsonb NOT NULL DEFAULT '{}',
                        ALTER COLUMN link TYPE text,
                        DROP COLUMN id;
                    ALTER TABLE external_jobs DROP CONSTRAINT IF EXISTS external_jobs_link_key;
                    ALTER TABLE external_jobs ADD PRIMARY KEY (link);
                END IF;
            END $$;
        """)


async def dispose_engine() -> None:
    """Dispose of the engine and close all connections.
    
    Should be called during application shutdown.
    """
    global engine
    if engine is not None:
        await engine.dispose()
        engine = None
