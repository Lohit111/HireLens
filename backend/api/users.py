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
    update_fcm_token,
    count_users_by_role,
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


class AutofillDetails(BaseModel):
    additional_info: str | None


async def autofill_candidate(user_id: uuid.UUID, db: AsyncSession = Depends(get_db)):
    user = await get_user_by_id(db, user_id, include_additional_info=True)
    if not user or user.role != UserRole.CANDIDATE:
        raise HTTPException(404, "Candidate not found")
    return user


@router.get("/{user_id}/autofill-details")
async def get_autofill_details(user=Depends(autofill_candidate)) -> AutofillDetails:
    return AutofillDetails(additional_info=user.additional_info)


@router.patch("/{user_id}/autofill-details")
async def save_autofill_details(
    details: AutofillDetails,
    user=Depends(autofill_candidate),
    db: AsyncSession = Depends(get_db),
) -> AutofillDetails:
    value = (details.additional_info or "").strip() or None
    user.additional_info = value
    await db.commit()
    return AutofillDetails(additional_info=value)


class ResumeUploadResponse(BaseModel):
    """Resume upload response."""

    user_id: uuid.UUID
    resume_path: str
    message: str


class FCMTokenUpdate(BaseModel):
    """FCM token update request."""

    fcm_token: str


class FCMTokenResponse(BaseModel):
    """FCM token update response."""

    user_id: uuid.UUID
    message: str


class UserCountResponse(BaseModel):
    """User count by role response."""

    role: UserRole
    count: int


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
    # Validate file type - check both content_type and filename
    content_type = file.content_type or ""
    filename = file.filename or ""
    
    is_pdf = (
        content_type == "application/pdf" or
        filename.lower().endswith(".pdf")
    )
    
    if not is_pdf:
        raise HTTPException(
            status_code=400,
            detail=f"Only PDF files allowed (got {content_type or 'unknown type'})"
        )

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


@router.post("/{user_id}/fcm-token", response_model=FCMTokenResponse)
async def update_user_fcm_token(
    user_id: uuid.UUID,
    request: FCMTokenUpdate,
    db: AsyncSession = Depends(get_db),
):
    """Update user's Firebase Cloud Messaging token.

    This endpoint should be called by the mobile app when it obtains
    a new FCM token from Firebase Cloud Messaging.

    Args:
        user_id: User ID (UUID).
        request: FCM token to update.
        db: Database session.

    Returns:
        FCMTokenResponse: Confirmation message.

    Raises:
        HTTPException: If user not found or update fails.
    """
    if not request.fcm_token or not request.fcm_token.strip():
        raise HTTPException(status_code=400, detail="FCM token cannot be empty")

    user = await get_user_by_id(db, user_id)
    if not user:
        raise HTTPException(status_code=404, detail="User not found")

    await update_fcm_token(db, user_id, request.fcm_token)
    await db.commit()

    print(f"[API] FCM token updated for user {user_id}")

    return FCMTokenResponse(
        user_id=user_id,
        message="FCM token updated successfully",
    )


@router.get("/count/role/{role}", response_model=UserCountResponse)
async def get_user_count_by_role(
    role: UserRole,
    db: AsyncSession = Depends(get_db),
):
    """Get total count of users with a specific role.

    Args:
        role: User role to count (candidate or employer).
        db: Database session.

    Returns:
        UserCountResponse: Count of users with the specified role.
    """
    count = await count_users_by_role(db, role)
    return UserCountResponse(
        role=role,
        count=count,
    )

