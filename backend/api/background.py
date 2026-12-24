"""Read external jobs imported by the standalone explorer."""

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from models import ExternalJob, get_db

router = APIRouter(prefix="/api/background", tags=["background"])


@router.get("/external-jobs")
async def external_jobs(db: AsyncSession = Depends(get_db)) -> list[str]:
    links = await db.scalars(
        select(ExternalJob.link).order_by(ExternalJob.posted_on.desc(), ExternalJob.link)
    )
    return list(links)
