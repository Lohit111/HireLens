"""User management API endpoints."""

from typing import Optional
import uuid

from fastapi import APIRouter, Depends, HTTPException, UploadFile, File, Form
from sqlalchemy.ext.asyncio import AsyncSession

from models.database import get_db
from models.enums import UserRole
from models.user import (
    create_user,
    get_user_by_id,
    get_user_by_email,
    update_resume,
)
from services.storage import get_storage_service

router = APIRouter(prefix="/api/users", tags=["users"])


# Pydantic models
from pydantic import BaseModel


class UserCreate(BaseModel):
    """Request to create a new user."""

    name: str
    email: str
    role: UserRole


class UserResponse(BaseModel):
    """User response."""

    id: uuid.UUID
    name: str
    email: str
    role: UserRole
    resume: Optional[str] = None
    fcm_token: Optional[str] = None
    created_at: str

    class Config:
        from_attributes = True


class ResumeUploadResponse(BaseModel):
    """Resume upload response."""

    user_id: uuid.UUID
    resume_path: str
    message: str


@router.post("/register", response_model=UserResponse)
async def register_user(
    user_data: UserCreate,
    db: AsyncSession = Depends(get_db),
):
    """Register a new user (employer or candidate).

    Args:
        user_data: User registration data with name, email, role.
        db: Database session.

    Returns:
        UserResponse: Created user details.

    Raises:
        HTTPException: If email already exists.
    """
    # Check if email already exists
    existing_user = await get_user_by_email(db, user_data.email)
    if existing_user:
        raise HTTPException(status_code=400, detail="Email already registered")

    # Create user
    user = await create_user(
        db,
        name=user_data.name,
        email=user_data.email,
        role=user_data.role,
    )
    await db.commit()

    return UserResponse(
        id=user.id,
        name=user.name,
        email=user.email,
        role=user.role,
        resume=user.resume,
        fcm_token=user.fcm_token,
        created_at=user.created_at.isoformat(),
    )


@router.get("/{email}", response_model=UserResponse)
async def get_user(
    email: str,
    db: AsyncSession = Depends(get_db),
):
    """Retrieve a user by email address.

    Args:
        email: User email.
        db: Database session.

    Returns:
        UserResponse: User details.

    Raises:
        HTTPException: If user not found.
    """
    user = await get_user_by_email(db, email)
    if not user:
        raise HTTPException(status_code=404, detail="User not found")

    return UserResponse(
        id=user.id,
        name=user.name,
        email=user.email,
        role=user.role,
        resume=user.resume,
        fcm_token=user.fcm_token,
        created_at=user.created_at.isoformat(),
    )


@router.post("/{user_id}/resume", response_model=ResumeUploadResponse)
async def upload_resume(
    user_id: uuid.UUID,
    file: UploadFile = File(...),
    db: AsyncSession = Depends(get_db),
):
    """Upload or overwrite a candidate's resume.

    Args:
        user_id: User ID (UUID).
        file: PDF resume file.
        db: Database session.

    Returns:
        ResumeUploadResponse: Upload confirmation with storage path.

    Raises:
        HTTPException: If validation fails or upload fails.
    """
    # Validate file type
    if file.content_type != "application/pdf":
        raise HTTPException(status_code=400, detail="Only PDF files allowed")

    # Read file content
    file_content = await file.read()

    # Validate file size (5 MB)
    if len(file_content) > 5 * 1024 * 1024:
        raise HTTPException(status_code=400, detail="File size exceeds 5 MB limit")

    # Check user exists
    user = await get_user_by_id(db, user_id)
    if not user:
        raise HTTPException(status_code=404, detail="User not found")

    # Upload to storage
    try:
        storage_service = get_storage_service()
        resume_path = storage_service.upload_resume(str(user_id), file_content)
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))

    # Update user resume path in database
    await update_resume(db, user_id, resume_path)
    await db.commit()

    return ResumeUploadResponse(
        user_id=user_id,
        resume_path=resume_path,
        message="Resume uploaded successfully",
    )
