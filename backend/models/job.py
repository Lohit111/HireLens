"""Job model and CRUD operations for HireLens."""

from datetime import datetime, timezone
from typing import Optional

import uuid
from sqlalchemy import String, Text, Boolean, JSON, Index, select, ForeignKey
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import Mapped, mapped_column, relationship

from models.database import Base


class Job(Base):
    """Job model representing a job posting created by an employer.
    
    Attributes:
        id: Unique identifier (UUID).
        employer_id: Foreign key to the employer user.
        title: Job title.
        description: Detailed job description.
        rubric: JSONB evaluation criteria, weights, and interview settings.
        is_active: Whether the job is currently accepting candidates.
        created_at: Timestamp when job was created.
        employer: Relationship to the employer user.
        interviews: Relationship to interviews for this job.
    """

    __tablename__ = "jobs"

    id: Mapped[uuid.UUID] = mapped_column(primary_key=True, default=uuid.uuid4)
    employer_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
    )
    title: Mapped[str] = mapped_column(String(255), nullable=False)
    description: Mapped[str] = mapped_column(Text, nullable=False)
    rubric: Mapped[dict] = mapped_column(JSON, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        default=lambda: datetime.now(timezone.utc),
        nullable=False,
    )

    # Relationships
    employer = relationship(
        "User",
        back_populates="jobs",
        foreign_keys=[employer_id],
    )
    interviews = relationship(
        "Interview",
        back_populates="job",
        foreign_keys="Interview.job_id",
        cascade="all, delete-orphan",
    )

    __table_args__ = (
        Index("ix_jobs_employer_id", "employer_id"),
        Index("ix_jobs_is_active", "is_active"),
    )


# CRUD Operations


async def create_job(
    db: AsyncSession,
    *,
    employer_id: uuid.UUID,
    title: str,
    description: str,
    rubric: dict,
) -> Job:
    """Create a new job posting.
    
    Args:
        db: Database session.
        employer_id: UUID of the employer creating the job.
        title: Job title.
        description: Detailed job description.
        rubric: JSONB object with evaluation criteria, weights, and interview settings.
        
    Returns:
        Job: The created job instance.
        
    Raises:
        SQLAlchemyError: If database constraint is violated.
    """
    job = Job(
        employer_id=employer_id,
        title=title,
        description=description,
        rubric=rubric,
    )
    db.add(job)
    await db.flush()
    return job


async def get_job_by_id(db: AsyncSession, job_id: uuid.UUID) -> Optional[Job]:
    """Get a job by ID.
    
    Args:
        db: Database session.
        job_id: Job's unique identifier.
        
    Returns:
        Job or None: The job if found.
    """
    result = await db.execute(select(Job).where(Job.id == job_id))
    return result.scalars().first()


async def get_active_jobs(
    db: AsyncSession,
    limit: int = 100,
    offset: int = 0,
) -> list[Job]:
    """Get all active job postings.
    
    Args:
        db: Database session.
        limit: Maximum number of jobs to return.
        offset: Number of jobs to skip.
        
    Returns:
        list[Job]: List of active job postings.
    """
    result = await db.execute(
        select(Job)
        .where(Job.is_active == True)
        .limit(limit)
        .offset(offset)
        .order_by(Job.created_at.desc())
    )
    return result.scalars().all()


async def get_jobs_by_employer(
    db: AsyncSession,
    employer_id: uuid.UUID,
    limit: int = 100,
    offset: int = 0,
) -> list[Job]:
    """Get all jobs created by a specific employer.
    
    Args:
        db: Database session.
        employer_id: UUID of the employer.
        limit: Maximum number of jobs to return.
        offset: Number of jobs to skip.
        
    Returns:
        list[Job]: List of jobs created by the employer.
    """
    result = await db.execute(
        select(Job)
        .where(Job.employer_id == employer_id)
        .limit(limit)
        .offset(offset)
        .order_by(Job.created_at.desc())
    )
    return result.scalars().all()


async def update_job(
    db: AsyncSession,
    job_id: uuid.UUID,
    **kwargs,
) -> Optional[Job]:
    """Update job fields.
    
    Args:
        db: Database session.
        job_id: Job's unique identifier.
        **kwargs: Fields to update (title, description, rubric, is_active).
        
    Returns:
        Job or None: The updated job if found.
        
    Raises:
        SQLAlchemyError: If database constraint is violated.
    """
    job = await get_job_by_id(db, job_id)
    if not job:
        return None

    # Update only provided fields
    allowed_fields = {"title", "description", "rubric", "is_active"}
    for field, value in kwargs.items():
        if field in allowed_fields and value is not None:
            setattr(job, field, value)

    await db.flush()
    return job


async def set_job_active_status(
    db: AsyncSession,
    job_id: uuid.UUID,
    is_active: bool,
) -> Optional[Job]:
    """Set the active status of a job.
    
    Args:
        db: Database session.
        job_id: Job's unique identifier.
        is_active: Whether the job should be active.
        
    Returns:
        Job or None: The updated job if found.
    """
    return await update_job(db, job_id, is_active=is_active)
