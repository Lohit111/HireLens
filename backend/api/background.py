"""Read discovered URLs and request discovery for the demo candidate."""

from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from models import ExternalJob, get_db
from services.worker_control import candidate_id, write_control

router = APIRouter(prefix="/api/background", tags=["background"])


def selected_candidate() -> UUID:
    try:
        candidate = candidate_id()
    except ValueError:
        raise HTTPException(503, "Invalid candidate configuration")
    if not candidate:
        raise HTTPException(503, "No candidate configured")
    return candidate


@router.get("/external-jobs")
async def external_jobs(db: AsyncSession = Depends(get_db)) -> list[str]:
    links = await db.scalars(select(ExternalJob.link).order_by(ExternalJob.link))
    return list(links)


@router.post("/discovery", status_code=202)
def request_discovery(candidate: UUID = Depends(selected_candidate)):
    write_control(candidate, "discovery", {"id": uuid4().hex})
    return {"queued": True}
