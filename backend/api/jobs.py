"""Job posting API endpoints."""

from typing import Optional
import uuid

from fastapi import APIRouter, Depends, HTTPException, BackgroundTasks
from pydantic import BaseModel
from sqlalchemy.ext.asyncio import AsyncSession

from models.database import get_db
from models.job import (
    create_job,
    get_job_by_id,
    get_active_jobs,
    get_jobs_by_employer,
    update_job,
    set_job_active_status,
)
from services.matcher_service import get_matcher_service

router = APIRouter(prefix="/api/jobs", tags=["jobs"])


# Pydantic models
class JobRubric(BaseModel):
    """Job evaluation rubric."""

    criteria: list  # [{name, weight, max_score}]
    required_topics: list  # [String]
    max_questions: int


class JobCreate(BaseModel):
    """Request to create a job."""

    employer_id: uuid.UUID
    title: str
    description: str
    rubric: JobRubric


class JobUpdate(BaseModel):
    """Request to update a job."""

    title: Optional[str] = None
    description: Optional[str] = None
    rubric: Optional[JobRubric] = None
    is_active: Optional[bool] = None


class JobResponse(BaseModel):
    """Job response."""

    id: uuid.UUID
    employer_id: uuid.UUID
    title: str
    description: str
    rubric: dict
    is_active: bool
    created_at: str

    class Config:
        from_attributes = True


async def run_matcher_in_background(job_id: uuid.UUID, db: AsyncSession):
    """Run matcher scan in background after job creation."""
    print(f"\n[BACKGROUND] Starting matcher scan for job {job_id}")
    try:
        matcher_service = get_matcher_service()
        result = await matcher_service.scan_and_match_job(
            db=db,
            job_id=job_id,
            limit=100,
            offset=0,
        )
        print(f"[BACKGROUND] Matcher completed - Matched: {result.get('matched_candidates', 0)}, "
              f"Notifications: {result.get('notifications_sent', 0)}\n")
    except Exception as e:
        print(f"[BACKGROUND] Matcher failed: {e}\n")


@router.post("", response_model=JobResponse)
async def create_job_posting(
    job_data: JobCreate,
    background_tasks: BackgroundTasks,
    db: AsyncSession = Depends(get_db),
):
    """Create a new job posting.

    Args:
        job_data: Job details with title, description, and rubric.
        background_tasks: FastAPI background tasks.
        db: Database session.

    Returns:
        JobResponse: Created job details.
    """
    print(f"\n[JOB] Creating new job: {job_data.title}")
    
    job = await create_job(
        db,
        employer_id=job_data.employer_id,
        title=job_data.title,
        description=job_data.description,
        rubric=job_data.rubric.model_dump(),
    )
    await db.commit()

    print(f"[JOB] Job created: {job.id}")
    print(f"[JOB] Starting background matcher scan...")
    
    # Trigger matcher in background
    background_tasks.add_task(run_matcher_in_background, job.id, db)
    
    print(f"[JOB] Response sent - Matcher running in background\n")

    return JobResponse(
        id=job.id,
        employer_id=job.employer_id,
        title=job.title,
        description=job.description,
        rubric=job.rubric,
        is_active=job.is_active,
        created_at=job.created_at.isoformat(),
    )


@router.get("/{job_id}", response_model=JobResponse)
async def get_job(
    job_id: uuid.UUID,
    db: AsyncSession = Depends(get_db),
):
    """Get a job by ID.

    Args:
        job_id: Job UUID.
        db: Database session.

    Returns:
        JobResponse: Job details.

    Raises:
        HTTPException: If job not found.
    """
    job = await get_job_by_id(db, job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Job not found")

    return JobResponse(
        id=job.id,
        employer_id=job.employer_id,
        title=job.title,
        description=job.description,
        rubric=job.rubric,
        is_active=job.is_active,
        created_at=job.created_at.isoformat(),
    )


@router.get("", response_model=list[JobResponse])
async def list_active_jobs(
    limit: int = 100,
    offset: int = 0,
    db: AsyncSession = Depends(get_db),
):
    """List all active job postings.

    Args:
        limit: Maximum number of jobs to return.
        offset: Number of jobs to skip.
        db: Database session.

    Returns:
        list[JobResponse]: List of active jobs.
    """
    jobs = await get_active_jobs(db, limit=limit, offset=offset)

    return [
        JobResponse(
            id=job.id,
            employer_id=job.employer_id,
            title=job.title,
            description=job.description,
            rubric=job.rubric,
            is_active=job.is_active,
            created_at=job.created_at.isoformat(),
        )
        for job in jobs
    ]


@router.get("/employer/{employer_id}", response_model=list[JobResponse])
async def get_employer_jobs(
    employer_id: uuid.UUID,
    limit: int = 100,
    offset: int = 0,
    db: AsyncSession = Depends(get_db),
):
    """Get all jobs created by an employer.

    Args:
        employer_id: Employer UUID.
        limit: Maximum number of jobs to return.
        offset: Number of jobs to skip.
        db: Database session.

    Returns:
        list[JobResponse]: List of employer's jobs.
    """
    jobs = await get_jobs_by_employer(db, employer_id, limit=limit, offset=offset)

    return [
        JobResponse(
            id=job.id,
            employer_id=job.employer_id,
            title=job.title,
            description=job.description,
            rubric=job.rubric,
            is_active=job.is_active,
            created_at=job.created_at.isoformat(),
        )
        for job in jobs
    ]


@router.patch("/{job_id}", response_model=JobResponse)
async def update_job_details(
    job_id: uuid.UUID,
    job_data: JobUpdate,
    db: AsyncSession = Depends(get_db),
):
    """Update job details.

    Args:
        job_id: Job UUID.
        job_data: Fields to update.
        db: Database session.

    Returns:
        JobResponse: Updated job details.

    Raises:
        HTTPException: If job not found.
    """
    # Prepare update kwargs
    update_kwargs = {}
    if job_data.title is not None:
        update_kwargs["title"] = job_data.title
    if job_data.description is not None:
        update_kwargs["description"] = job_data.description
    if job_data.rubric is not None:
        update_kwargs["rubric"] = job_data.rubric.model_dump()
    if job_data.is_active is not None:
        update_kwargs["is_active"] = job_data.is_active

    job = await update_job(db, job_id, **update_kwargs)
    if not job:
        raise HTTPException(status_code=404, detail="Job not found")

    await db.commit()

    return JobResponse(
        id=job.id,
        employer_id=job.employer_id,
        title=job.title,
        description=job.description,
        rubric=job.rubric,
        is_active=job.is_active,
        created_at=job.created_at.isoformat(),
    )


@router.patch("/{job_id}/status", response_model=JobResponse)
async def set_job_status(
    job_id: uuid.UUID,
    is_active: bool,
    db: AsyncSession = Depends(get_db),
):
    """Set job active/inactive status.

    Args:
        job_id: Job UUID.
        is_active: Desired status.
        db: Database session.

    Returns:
        JobResponse: Updated job details.

    Raises:
        HTTPException: If job not found.
    """
    job = await set_job_active_status(db, job_id, is_active)
    if not job:
        raise HTTPException(status_code=404, detail="Job not found")

    await db.commit()

    return JobResponse(
        id=job.id,
        employer_id=job.employer_id,
        title=job.title,
        description=job.description,
        rubric=job.rubric,
        is_active=job.is_active,
        created_at=job.created_at.isoformat(),
    )



@router.get("/{job_id}", response_model=JobResponse)
async def get_job(
    job_id: uuid.UUID,
    db: AsyncSession = Depends(get_db),
):
    """Get a job by ID.

    Args:
        job_id: Job UUID.
        db: Database session.

    Returns:
        JobResponse: Job details.

    Raises:
        HTTPException: If job not found.
    """
    job = await get_job_by_id(db, job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Job not found")

    return JobResponse(
        id=job.id,
        employer_id=job.employer_id,
        title=job.title,
        description=job.description,
        rubric=job.rubric,
        is_active=job.is_active,
        created_at=job.created_at.isoformat(),
    )


@router.get("", response_model=list[JobResponse])
async def list_active_jobs(
    limit: int = 100,
    offset: int = 0,
    db: AsyncSession = Depends(get_db),
):
    """List all active job postings.

    Args:
        limit: Maximum number of jobs to return.
        offset: Number of jobs to skip.
        db: Database session.

    Returns:
        list[JobResponse]: List of active jobs.
    """
    jobs = await get_active_jobs(db, limit=limit, offset=offset)

    return [
        JobResponse(
            id=job.id,
            employer_id=job.employer_id,
            title=job.title,
            description=job.description,
            rubric=job.rubric,
            is_active=job.is_active,
            created_at=job.created_at.isoformat(),
        )
        for job in jobs
    ]


@router.get("/employer/{employer_id}", response_model=list[JobResponse])
async def get_employer_jobs(
    employer_id: uuid.UUID,
    limit: int = 100,
    offset: int = 0,
    db: AsyncSession = Depends(get_db),
):
    """Get all jobs created by an employer.

    Args:
        employer_id: Employer UUID.
        limit: Maximum number of jobs to return.
        offset: Number of jobs to skip.
        db: Database session.

    Returns:
        list[JobResponse]: List of employer's jobs.
    """
    jobs = await get_jobs_by_employer(db, employer_id, limit=limit, offset=offset)

    return [
        JobResponse(
            id=job.id,
            employer_id=job.employer_id,
            title=job.title,
            description=job.description,
            rubric=job.rubric,
            is_active=job.is_active,
            created_at=job.created_at.isoformat(),
        )
        for job in jobs
    ]


@router.patch("/{job_id}", response_model=JobResponse)
async def update_job_details(
    job_id: uuid.UUID,
    job_data: JobUpdate,
    db: AsyncSession = Depends(get_db),
):
    """Update job details.

    Args:
        job_id: Job UUID.
        job_data: Fields to update.
        db: Database session.

    Returns:
        JobResponse: Updated job details.

    Raises:
        HTTPException: If job not found.
    """
    # Prepare update kwargs
    update_kwargs = {}
    if job_data.title is not None:
        update_kwargs["title"] = job_data.title
    if job_data.description is not None:
        update_kwargs["description"] = job_data.description
    if job_data.rubric is not None:
        update_kwargs["rubric"] = job_data.rubric.model_dump()
    if job_data.is_active is not None:
        update_kwargs["is_active"] = job_data.is_active

    job = await update_job(db, job_id, **update_kwargs)
    if not job:
        raise HTTPException(status_code=404, detail="Job not found")

    await db.commit()

    return JobResponse(
        id=job.id,
        employer_id=job.employer_id,
        title=job.title,
        description=job.description,
        rubric=job.rubric,
        is_active=job.is_active,
        created_at=job.created_at.isoformat(),
    )


@router.patch("/{job_id}/status", response_model=JobResponse)
async def set_job_status(
    job_id: uuid.UUID,
    is_active: bool,
    db: AsyncSession = Depends(get_db),
):
    """Set job active/inactive status.

    Args:
        job_id: Job UUID.
        is_active: Desired status.
        db: Database session.

    Returns:
        JobResponse: Updated job details.

    Raises:
        HTTPException: If job not found.
    """
    job = await set_job_active_status(db, job_id, is_active)
    if not job:
        raise HTTPException(status_code=404, detail="Job not found")

    await db.commit()

    return JobResponse(
        id=job.id,
        employer_id=job.employer_id,
        title=job.title,
        description=job.description,
        rubric=job.rubric,
        is_active=job.is_active,
        created_at=job.created_at.isoformat(),
    )
