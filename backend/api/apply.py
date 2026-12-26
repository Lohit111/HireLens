"""Prepare a candidate application for the in-app agent."""

import asyncio
from uuid import UUID, uuid4
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, ConfigDict, Field
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession

from models import Application, ExternalJob, UserRole, get_db
from models.user import get_user_by_id
from services.application_agent.session import Session, sessions, register
from services.storage import get_storage_service

router = APIRouter(tags=["applications"])


class ApplyRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    uid: UUID


class ApplicationResponse(ApplyRequest):
    id: UUID
    externaljobid: UUID
    status: str


class SessionRequest(BaseModel):
    token: str
    action: Literal["poll", "answer", "skip", "cancel"]
    key: str = ""
    answer: str = Field(default="", max_length=6000)


async def interact(job_id, request):
    session = sessions.get(request.token)
    if not session or session.job_id != job_id:
        raise HTTPException(410, "Application session expired. Start again.")
    if request.action == "cancel":
        if session.submitting:
            raise HTTPException(409, "Submission is already in progress.")
        if session.task is None:
            sessions.pop(session.token, None)
            await session.persist("cancelled")
        elif not session.task.done():
            session.task.cancel()
        return {"status": "cancelled"}
    if request.action in ("answer", "skip"):
        session.respond(request.key, None if request.action == "skip" else request.answer)
        return {"status": "running"}
    if session.task is None:
        session.task = asyncio.create_task(session.run())
    return session.snapshot()


@router.post("/apply/{extern_job_id}")
async def start_application(
    extern_job_id: UUID, request: ApplyRequest | SessionRequest, db: AsyncSession = Depends(get_db),
) -> dict:
    if isinstance(request, SessionRequest):
        return await interact(extern_job_id, request)
    user = await get_user_by_id(db, request.uid, include_additional_info=True)
    if not user or user.role != UserRole.CANDIDATE:
        raise HTTPException(404, "Candidate not found.")
    job = await db.scalar(select(ExternalJob).where(ExternalJob.id == extern_job_id))
    if job is None:
        raise HTTPException(404, "Job no longer available.")

    try:
        resume = user.resume and await asyncio.to_thread(
            get_storage_service().download_resume, str(user.id)
        )
    except ValueError as exc:
        raise HTTPException(503, "Could not read your resume. Try again later.") from exc
    if not resume:
        raise HTTPException(409, "Upload your resume in Profile before applying.")

    # Atomically replace only this candidate's attempt for this job.
    application = ApplicationResponse(
        id=uuid4(), uid=user.id, externaljobid=job.id, status="started"
    )
    stmt = insert(Application).values(**application.model_dump())
    result = await db.execute(stmt.on_conflict_do_update(
        index_elements=[Application.uid, Application.externaljobid],
        set_={"id": stmt.excluded.id, "status": stmt.excluded.status},
        where=Application.status != "submitting",
    ))
    if not result.rowcount:
        raise HTTPException(409, "Submission is already in progress.")
    await db.commit()
    session = Session(
        id=application.id, uid=user.id, job_id=job.id, url=job.link,
        job={"description": job.description[:12000],
             "title": job.other_blob.get("title"), "company": job.other_blob.get("company")},
        resume=resume,
        profile={"name": user.name, "email": user.email,
                 "voluntary": user.additional_info or ""},
    )
    register(session)
    return {**session.snapshot(), "token": session.token}
