"""Interview model and CRUD operations for HireLens."""

from datetime import datetime, timezone
from typing import Optional

import uuid
from sqlalchemy import (
    Float,
    JSON,
    Index,
    select,
    ForeignKey,
    Enum as SQLEnum,
    and_,
    desc,
    asc,
)
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import Mapped, mapped_column, relationship

from models.database import Base
from models.enums import InterviewStatus


class Interview(Base):
    """Interview model representing a candidate's interview for a job.
    
    Attributes:
        id: Unique identifier (UUID).
        candidate_id: Foreign key to the candidate user.
        job_id: Foreign key to the job.
        conversation: JSONB list of questions and answers.
        evaluation: JSONB object with Scoring Agent's evaluation.
        score: Final interview score.
        status: Interview status (started, processing, processed).
        created_at: Timestamp when interview was created.
        candidate: Relationship to the candidate user.
        job: Relationship to the job.
    """

    __tablename__ = "interviews"

    id: Mapped[uuid.UUID] = mapped_column(primary_key=True, default=uuid.uuid4)
    candidate_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
    )
    job_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("jobs.id", ondelete="CASCADE"),
        nullable=False,
    )
    conversation: Mapped[list] = mapped_column(JSON, default=list, nullable=False)
    evaluation: Mapped[Optional[dict]] = mapped_column(JSON, nullable=True)
    score: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    status: Mapped[InterviewStatus] = mapped_column(
        SQLEnum(
            InterviewStatus,
            native_enum=True,
            values_callable=lambda x: [e.value for e in x],
        ),
        default=InterviewStatus.STARTED,
        nullable=False,
    )
    created_at: Mapped[datetime] = mapped_column(
        default=lambda: datetime.now(timezone.utc),
        nullable=False,
    )

    # Relationships
    candidate = relationship(
        "User",
        back_populates="interviews",
        foreign_keys=[candidate_id],
    )
    job = relationship(
        "Job",
        back_populates="interviews",
        foreign_keys=[job_id],
    )

    __table_args__ = (
        Index("ix_interviews_candidate_id", "candidate_id"),
        Index("ix_interviews_job_id", "job_id"),
        Index("ix_interviews_status", "status"),
    )


# CRUD Operations


async def create_interview(
    db: AsyncSession,
    *,
    candidate_id: uuid.UUID,
    job_id: uuid.UUID,
) -> Interview:
    """Create a new interview record.
    
    Args:
        db: Database session.
        candidate_id: UUID of the candidate.
        job_id: UUID of the job.
        
    Returns:
        Interview: The created interview instance.
        
    Raises:
        SQLAlchemyError: If database constraint is violated.
    """
    interview = Interview(
        candidate_id=candidate_id,
        job_id=job_id,
    )
    db.add(interview)
    await db.flush()
    return interview


async def get_interview_by_id(db: AsyncSession, interview_id: uuid.UUID) -> Optional[Interview]:
    """Get an interview by ID.
    
    Args:
        db: Database session.
        interview_id: Interview's unique identifier.
        
    Returns:
        Interview or None: The interview if found.
    """
    result = await db.execute(select(Interview).where(Interview.id == interview_id))
    return result.scalars().first()


async def get_interview_by_candidate_and_job(
    db: AsyncSession,
    candidate_id: uuid.UUID,
    job_id: uuid.UUID,
) -> Optional[Interview]:
    """Get an interview for a specific candidate and job.
    
    Args:
        db: Database session.
        candidate_id: UUID of the candidate.
        job_id: UUID of the job.
        
    Returns:
        Interview or None: The interview if found.
    """
    result = await db.execute(
        select(Interview).where(
            and_(
                Interview.candidate_id == candidate_id,
                Interview.job_id == job_id,
            )
        )
    )
    return result.scalars().first()


async def get_interviews_by_candidate(
    db: AsyncSession,
    candidate_id: uuid.UUID,
    limit: int = 100,
    offset: int = 0,
) -> list[Interview]:
    """Get all interviews for a candidate.
    
    Args:
        db: Database session.
        candidate_id: UUID of the candidate.
        limit: Maximum number of interviews to return.
        offset: Number of interviews to skip.
        
    Returns:
        list[Interview]: List of interviews for the candidate.
    """
    result = await db.execute(
        select(Interview)
        .where(Interview.candidate_id == candidate_id)
        .limit(limit)
        .offset(offset)
        .order_by(Interview.created_at.desc())
    )
    return result.scalars().all()


async def get_interviews_by_job(
    db: AsyncSession,
    job_id: uuid.UUID,
    limit: int = 100,
    offset: int = 0,
) -> list[Interview]:
    """Get all interviews for a job.
    
    Args:
        db: Database session.
        job_id: UUID of the job.
        limit: Maximum number of interviews to return.
        offset: Number of interviews to skip.
        
    Returns:
        list[Interview]: List of interviews for the job.
    """
    result = await db.execute(
        select(Interview)
        .where(Interview.job_id == job_id)
        .limit(limit)
        .offset(offset)
        .order_by(Interview.created_at.desc())
    )
    return result.scalars().all()


async def get_interviews_by_status(
    db: AsyncSession,
    status: InterviewStatus,
    limit: int = 100,
    offset: int = 0,
) -> list[Interview]:
    """Get all interviews with a specific status.
    
    Args:
        db: Database session.
        status: Interview status to filter by.
        limit: Maximum number of interviews to return.
        offset: Number of interviews to skip.
        
    Returns:
        list[Interview]: List of interviews with the specified status.
    """
    result = await db.execute(
        select(Interview)
        .where(Interview.status == status)
        .limit(limit)
        .offset(offset)
        .order_by(Interview.created_at.desc())
    )
    return result.scalars().all()


async def update_conversation(
    db: AsyncSession,
    interview_id: uuid.UUID,
    conversation: list,
) -> Optional[Interview]:
    """Update interview conversation (questions and answers).
    
    Args:
        db: Database session.
        interview_id: Interview's unique identifier.
        conversation: Updated conversation list in JSONB format.
        
    Returns:
        Interview or None: The updated interview if found.
    """
    interview = await get_interview_by_id(db, interview_id)
    if not interview:
        return None

    interview.conversation = conversation
    await db.flush()
    return interview


async def update_interview_status(
    db: AsyncSession,
    interview_id: uuid.UUID,
    status: InterviewStatus,
) -> Optional[Interview]:
    """Update interview status.
    
    Args:
        db: Database session.
        interview_id: Interview's unique identifier.
        status: New interview status.
        
    Returns:
        Interview or None: The updated interview if found.
    """
    interview = await get_interview_by_id(db, interview_id)
    if not interview:
        return None

    interview.status = status
    await db.flush()
    return interview


async def update_interview_evaluation(
    db: AsyncSession,
    interview_id: uuid.UUID,
    evaluation: dict,
    score: float,
) -> Optional[Interview]:
    """Update interview evaluation and score, setting status to PROCESSED.
    
    This method updates the evaluation, score, and status in a single transaction.
    The caller is responsible for transaction management.
    
    Args:
        db: Database session.
        interview_id: Interview's unique identifier.
        evaluation: Evaluation object from Scoring Agent.
        score: Final interview score.
        
    Returns:
        Interview or None: The updated interview if found.
    """
    interview = await get_interview_by_id(db, interview_id)
    if not interview:
        return None

    interview.evaluation = evaluation
    interview.score = score
    interview.status = InterviewStatus.PROCESSED
    await db.flush()
    return interview


async def get_ranked_interviews_by_job(
    db: AsyncSession,
    job_id: uuid.UUID,
    limit: int = 100,
    offset: int = 0,
) -> list[Interview]:
    """Get processed interviews for a job, ranked by score (highest first).
    
    Returns only interviews with status PROCESSED, ordered by score descending,
    with null scores last. Uses created_at as a deterministic tie-breaker.
    
    Args:
        db: Database session.
        job_id: UUID of the job.
        limit: Maximum number of interviews to return.
        offset: Number of interviews to skip.
        
    Returns:
        list[Interview]: List of processed interviews ranked by score.
    """
    result = await db.execute(
        select(Interview)
        .where(
            and_(
                Interview.job_id == job_id,
                Interview.status == InterviewStatus.PROCESSED,
            )
        )
        .order_by(
            desc(Interview.score.isnot(None)),  # Non-null scores first
            desc(Interview.score),  # Then by score descending
            asc(Interview.created_at),  # Deterministic tie-breaker
        )
        .limit(limit)
        .offset(offset)
    )
    return result.scalars().all()
