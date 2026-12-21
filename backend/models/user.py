"""User model and CRUD operations for HireLens."""

from datetime import datetime
from typing import Optional

import uuid
from sqlalchemy import String, Text, Enum as SQLEnum, Index, select, func
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import Mapped, mapped_column, relationship, undefer

from models.database import Base
from models.enums import UserRole


class User(Base):
    """User model representing employers and candidates.
    
    Attributes:
        id: Unique identifier (UUID).
        name: User's full name.
        email: User's email address (unique).
        role: User role (employer or candidate).
        resume: Path to candidate's resume in storage (nullable).
        fcm_token: Firebase Cloud Messaging token (nullable).
        created_at: Timestamp when user was created.
        jobs: Relationship to jobs created by employer.
        interviews: Relationship to interviews participated in by candidate.
    """

    __tablename__ = "users"

    id: Mapped[uuid.UUID] = mapped_column(primary_key=True, default=uuid.uuid4)
    name: Mapped[str] = mapped_column(String(255), nullable=False)
    email: Mapped[str] = mapped_column(String(255), nullable=False, unique=True)
    role: Mapped[UserRole] = mapped_column(
        SQLEnum(UserRole, native_enum=True, values_callable=lambda x: [e.value for e in x]),
        nullable=False,
    )
    resume: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    additional_info: Mapped[Optional[str]] = mapped_column(Text, nullable=True, deferred=True)
    fcm_token: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        default=datetime.utcnow,
        nullable=False,
    )

    # Relationships
    jobs = relationship(
        "Job",
        back_populates="employer",
        foreign_keys="Job.employer_id",
        cascade="all, delete-orphan",
    )
    interviews = relationship(
        "Interview",
        back_populates="candidate",
        foreign_keys="Interview.candidate_id",
        cascade="all, delete-orphan",
    )

    __table_args__ = (
        Index("ix_users_email", "email"),
        Index("ix_users_role", "role"),
    )


# CRUD Operations


async def create_user(
    db: AsyncSession,
    *,
    name: str,
    email: str,
    role: UserRole,
    resume: Optional[str] = None,
    fcm_token: Optional[str] = None,
) -> User:
    """Create a new user in the database.
    
    Args:
        db: Database session.
        name: User's full name.
        email: User's email address.
        role: User role (employer or candidate).
        resume: Path to candidate's resume (optional).
        fcm_token: Firebase Cloud Messaging token (optional).
        
    Returns:
        User: The created user instance.
        
    Raises:
        SQLAlchemyError: If database constraint is violated.
    """
    user = User(
        name=name,
        email=email,
        role=role,
        resume=resume,
        fcm_token=fcm_token,
    )
    db.add(user)
    await db.flush()
    return user


async def get_user_by_id(
    db: AsyncSession, user_id: uuid.UUID, *, include_additional_info: bool = False
) -> Optional[User]:
    """Get a user by ID.
    
    Args:
        db: Database session.
        user_id: User's unique identifier.
        
    Returns:
        User or None: The user if found.
    """
    query = select(User).where(User.id == user_id)
    if include_additional_info:
        query = query.options(undefer(User.additional_info))
    result = await db.execute(query)
    return result.scalars().first()


async def get_user_by_email(db: AsyncSession, email: str) -> Optional[User]:
    """Get a user by email address.
    
    Args:
        db: Database session.
        email: User's email address.
        
    Returns:
        User or None: The user if found.
    """
    result = await db.execute(select(User).where(User.email == email))
    return result.scalars().first()


async def get_users_by_role(
    db: AsyncSession,
    role: UserRole,
    limit: int = 100,
    offset: int = 0,
) -> list[User]:
    """Get all users with a specific role.
    
    Args:
        db: Database session.
        role: User role to filter by.
        limit: Maximum number of users to return.
        offset: Number of users to skip.
        
    Returns:
        list[User]: List of users with the specified role.
    """
    result = await db.execute(
        select(User)
        .where(User.role == role)
        .limit(limit)
        .offset(offset)
        .order_by(User.created_at.desc())
    )
    return result.scalars().all()


async def get_candidates_with_resumes(
    db: AsyncSession,
    limit: int = 100,
    offset: int = 0,
) -> list[User]:
    """Get all candidates who have uploaded a resume.
    
    Args:
        db: Database session.
        limit: Maximum number of candidates to return.
        offset: Number of candidates to skip.
        
    Returns:
        list[User]: List of candidates with resumes.
    """
    result = await db.execute(
        select(User)
        .where(User.role == UserRole.CANDIDATE)
        .where(User.resume.isnot(None))
        .limit(limit)
        .offset(offset)
        .order_by(User.created_at.desc())
    )
    return result.scalars().all()


async def update_user(
    db: AsyncSession,
    user_id: uuid.UUID,
    **kwargs,
) -> Optional[User]:
    """Update user fields.
    
    Args:
        db: Database session.
        user_id: User's unique identifier.
        **kwargs: Fields to update (name, email, role, resume, fcm_token).
        
    Returns:
        User or None: The updated user if found.
        
    Raises:
        SQLAlchemyError: If database constraint is violated.
    """
    user = await get_user_by_id(db, user_id)
    if not user:
        return None

    # Update only provided fields
    allowed_fields = {"name", "email", "role", "resume", "fcm_token"}
    for field, value in kwargs.items():
        if field in allowed_fields and value is not None:
            setattr(user, field, value)

    await db.flush()
    return user


async def update_resume(
    db: AsyncSession,
    user_id: uuid.UUID,
    resume_path: str,
) -> Optional[User]:
    """Update a candidate's resume path.
    
    Args:
        db: Database session.
        user_id: User's unique identifier.
        resume_path: Path to the resume in storage.
        
    Returns:
        User or None: The updated user if found.
    """
    return await update_user(db, user_id, resume=resume_path)


async def update_fcm_token(
    db: AsyncSession,
    user_id: uuid.UUID,
    fcm_token: str,
) -> Optional[User]:
    """Update a user's Firebase Cloud Messaging token.
    
    Args:
        db: Database session.
        user_id: User's unique identifier.
        fcm_token: Firebase Cloud Messaging token.
        
    Returns:
        User or None: The updated user if found.
    """
    return await update_user(db, user_id, fcm_token=fcm_token)


async def count_users_by_role(
    db: AsyncSession,
    role: UserRole,
) -> int:
    """Count total users with a specific role.
    
    Args:
        db: Database session.
        role: User role to count.
        
    Returns:
        int: Total count of users with the specified role.
    """
    result = await db.execute(
        select(func.count(User.id)).where(User.role == role)
    )
    return result.scalar() or 0
