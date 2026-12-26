"""Score submitted interviews immediately and recover unfinished work."""

import asyncio
import logging
from uuid import UUID

from sqlalchemy import select

from models import Interview, InterviewStatus, Job, User, database
from services.notifications import send_interview_notification
from services.scoring_agent import get_scoring_agent
from services.storage import resolve_candidate_resume_text

logger = logging.getLogger(__name__)
POLL_SECONDS = 60


async def score_pending_interview(interview_id: UUID) -> None:
    try:
        async with database.async_session_factory.begin() as db:
            # Submission and recovery can race. Only one task owns the row
            # until the evaluation commits or the transaction rolls back.
            row = (await db.execute(
                select(Interview, Job, User)
                .join(Job, Job.id == Interview.job_id)
                .join(User, User.id == Interview.candidate_id)
                .where(Interview.id == interview_id, Interview.status == InterviewStatus.PROCESSING)
                .with_for_update(of=Interview, skip_locked=True)
            )).one_or_none()
            if row is None:
                return
            interview, job, candidate = row
            resume = await asyncio.to_thread(
                resolve_candidate_resume_text, str(candidate.id), candidate.resume
            )
            async with asyncio.timeout(180):
                evaluation = await get_scoring_agent().score_interview(
                    interview_id=interview.id,
                    job_id=job.id,
                    criteria=job.rubric.get("criteria", []),
                    conversation=interview.conversation,
                    job_description=job.description,
                    job_title=job.title,
                    required_topics=job.rubric.get("required_topics", []),
                    candidate_resume=resume,
                )
            if not evaluation:
                logger.warning("No evaluation returned for interview %s", interview_id)
                return
            interview.score = evaluation["weighted_total"]
            interview.evaluation = evaluation
            interview.status = InterviewStatus.PROCESSED
    except Exception:
        logger.exception("Scoring failed for %s. Will retry on the next pass.", interview_id)
        return

    # Notifications must never cause a committed interview to be scored again.
    if candidate.fcm_token:
        try:
            await send_interview_notification(
                candidate_id=candidate.id,
                candidate_name=candidate.name,
                candidate_email=candidate.email,
                fcm_token=candidate.fcm_token,
                interview_id=interview_id,
                job_title=job.title,
                message="Your score and feedback are ready. Open the Interviews tab to view them.",
            )
        except Exception:
            logger.exception("Could not notify candidate for interview %s", interview_id)


async def score_pending_interviews() -> None:
    session_factory = database.async_session_factory
    if session_factory is None:
        raise RuntimeError("Database async session factory is not configured")
    async with session_factory() as db:
        ids = (await db.scalars(
            select(Interview.id)
            .where(Interview.status == InterviewStatus.PROCESSING)
            .order_by(Interview.created_at, Interview.id)
        )).all()
    for interview_id in ids:
        await score_pending_interview(interview_id)


async def scoring_worker() -> None:
    while True:
        try:
            await score_pending_interviews()
        except Exception:
            logger.exception("Could not scan interviews for scoring")
        await asyncio.sleep(POLL_SECONDS)
