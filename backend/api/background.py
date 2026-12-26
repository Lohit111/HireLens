"""Read external jobs imported by the standalone explorer."""

from datetime import datetime
from uuid import UUID

from fastapi import APIRouter, Depends
from pydantic import BaseModel, ConfigDict
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from models import ExternalJob, get_db

router = APIRouter(prefix="/api/background", tags=["background"])


class ExternalJobDetails(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: UUID
    link: str
    description: str
    posted_on: datetime
    other_blob: dict[str, object]


@router.get("/external-jobs")
async def external_jobs(
    db: AsyncSession = Depends(get_db), details: bool = False,
) -> list[ExternalJobDetails] | list[str]:
    query = select(ExternalJob) if details else select(ExternalJob.link)
    rows = await db.scalars(
        query.order_by(ExternalJob.posted_on.desc(), ExternalJob.link)
    )
    if details:
        return [ExternalJobDetails.model_validate(row) for row in rows]
    return list(rows)
