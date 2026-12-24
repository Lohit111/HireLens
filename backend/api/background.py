"""Read external jobs and trigger a listing import."""

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from models import ExternalJob, get_db
from services.job_explorer_agent.runner import start

router = APIRouter(prefix="/api/background", tags=["background"])


@router.get("/external-jobs")
async def external_jobs(db: AsyncSession = Depends(get_db)) -> list[str]:
    links = await db.scalars(
        select(ExternalJob.link).order_by(ExternalJob.posted_on.desc(), ExternalJob.link)
    )
    return list(links)


@router.post("/discovery", status_code=202)
async def request_discovery():
    start()
    return {"queued": True}
