"""Interview API endpoints with adaptive questioning and scoring."""

import logging
from typing import Optional
import uuid
import asyncio

from fastapi import APIRouter, Depends, HTTPException, BackgroundTasks
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from models.database import get_db
from models.enums import InterviewStatus
from models.interview import (
    Interview,
    create_interview,
    get_interview_by_id,
    get_interview_by_candidate_and_job,
    get_interviews_by_candidate,
    get_interviews_by_job,
    get_interviews_by_status,
    update_conversation,
    update_interview_status,
    update_interview_evaluation,
    get_ranked_interviews_by_job,
)
from models.job import Job, get_job_by_id
from models.user import User, get_user_by_id
from services.agents import get_questioning_agent, get_scoring_agent
from services.storage import resolve_candidate_resume_text

router = APIRouter(prefix="/api/interviews", tags=["interviews"])
logger = logging.getLogger(__name__)


# Pydantic models
class QuestionItem(BaseModel):
    """Interview question item."""

    question_number: int
    question: str
    topic: str
    difficulty: str
    answer: Optional[str] = None


class InterviewStart(BaseModel):
    """Request to start an interview."""

    candidate_id: uuid.UUID
    job_id: uuid.UUID


class AnswerSubmission(BaseModel):
    """Request to submit an answer."""

    answer: str


class InterviewResponse(BaseModel):
    """Interview response."""

    id: uuid.UUID
    candidate_id: uuid.UUID
    job_id: uuid.UUID
    conversation: list
    evaluation: Optional[dict] = None
    score: Optional[float] = None
    status: str
    created_at: str

    class Config:
        from_attributes = True


class NextQuestionResponse(BaseModel):
    """Next question response."""

    question_number: int
    question: str
    topic: str
    difficulty: str
    reasoning: Optional[str] = None
    feedback: Optional[str] = None
    topics_covered: list[str] = []


class SubmitAnswerResponse(BaseModel):
    """Answer submission response."""

    interview_id: uuid.UUID
    question_number: int
    message: str
    has_next_question: bool


@router.post("", response_model=InterviewResponse)
async def start_interview(
    data: InterviewStart,
    db: AsyncSession = Depends(get_db),
):
    """Start a new interview.

    Args:
        data: Candidate and job IDs.
        db: Database session.

    Returns:
        InterviewResponse: Created interview with STARTED status.

    Raises:
        HTTPException: If candidate/job not found or interview already exists.
    """
    # Validate candidate exists
    candidate = await get_user_by_id(db, data.candidate_id)
    if not candidate:
        raise HTTPException(status_code=404, detail="Candidate not found")

    # Validate job exists
    job = await get_job_by_id(db, data.job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Job not found")

    # Check if interview already exists for this candidate-job pair
    existing = await get_interview_by_candidate_and_job(db, data.candidate_id, data.job_id)
    if existing:
        raise HTTPException(
            status_code=400,
            detail="Interview already exists for this candidate-job pair",
        )

    # Create interview
    interview = await create_interview(
        db,
        candidate_id=data.candidate_id,
        job_id=data.job_id,
    )
    await db.commit()

    return InterviewResponse(
        id=interview.id,
        candidate_id=interview.candidate_id,
        job_id=interview.job_id,
        conversation=interview.conversation,
        evaluation=interview.evaluation,
        score=interview.score,
        status=interview.status.value,
        created_at=interview.created_at.isoformat(),
    )


@router.get("/{interview_id}", response_model=InterviewResponse)
async def get_interview(
    interview_id: uuid.UUID,
    db: AsyncSession = Depends(get_db),
):
    """Get an interview by ID.

    Args:
        interview_id: Interview UUID.
        db: Database session.

    Returns:
        InterviewResponse: Interview details.

    Raises:
        HTTPException: If interview not found.
    """
    interview = await get_interview_by_id(db, interview_id)
    if not interview:
        raise HTTPException(status_code=404, detail="Interview not found")

    return InterviewResponse(
        id=interview.id,
        candidate_id=interview.candidate_id,
        job_id=interview.job_id,
        conversation=interview.conversation,
        evaluation=interview.evaluation,
        score=interview.score,
        status=interview.status.value,
        created_at=interview.created_at.isoformat(),
    )


@router.get("", response_model=list[InterviewResponse])
async def list_candidate_interviews(
    candidate_id: uuid.UUID,
    limit: int = 100,
    offset: int = 0,
    db: AsyncSession = Depends(get_db),
):
    """List all interviews for a candidate.

    Args:
        candidate_id: Candidate UUID.
        limit: Maximum number to return.
        offset: Number to skip.
        db: Database session.

    Returns:
        list[InterviewResponse]: Candidate's interviews.
    """
    interviews = await get_interviews_by_candidate(
        db, candidate_id, limit=limit, offset=offset
    )

    return [
        InterviewResponse(
            id=interview.id,
            candidate_id=interview.candidate_id,
            job_id=interview.job_id,
            conversation=interview.conversation,
            evaluation=interview.evaluation,
            score=interview.score,
            status=interview.status.value,
            created_at=interview.created_at.isoformat(),
        )
        for interview in interviews
    ]


@router.post("/{interview_id}/next-question", response_model=NextQuestionResponse)
async def get_next_question(
    interview_id: uuid.UUID,
    db: AsyncSession = Depends(get_db),
):
    """Get the next interview question (adaptive).

    Calls the Questioning Agent to generate the next question based on:
    - Previous answers
    - Topics already covered
    - Required topics
    - Maximum questions limit

    Args:
        interview_id: Interview UUID.
        db: Database session.

    Returns:
        NextQuestionResponse: Next question details.

    Raises:
        HTTPException: If interview not found, completed, or agent fails.
    """
    interview = await get_interview_by_id(db, interview_id)
    if not interview:
        raise HTTPException(status_code=404, detail="Interview not found")

    # Only allow questions if interview is STARTED or PROCESSING
    if interview.status == InterviewStatus.PROCESSED:
        raise HTTPException(status_code=400, detail="Interview is already completed")

    # Fetch related data
    job = await get_job_by_id(db, interview.job_id)
    if not job:
        raise HTTPException(status_code=404, detail="Job not found")

    candidate = await get_user_by_id(db, interview.candidate_id)
    if not candidate:
        raise HTTPException(status_code=404, detail="Candidate not found")

    existing_conversation = [dict(q) for q in (interview.conversation or [])]

    # Set status to PROCESSING when interview becomes active
    if interview.status == InterviewStatus.STARTED:
        await update_interview_status(db, interview_id, InterviewStatus.PROCESSING)
        await db.commit()

    # Return pending unanswered question idempotently instead of generating a duplicate
    if existing_conversation and existing_conversation[-1].get("answer") is None:
        pending = existing_conversation[-1]
        return NextQuestionResponse(
            question_number=pending["question_number"],
            question=pending["question"],
            topic=pending["topic"],
            difficulty=pending["difficulty"],
            reasoning=pending.get("reasoning"),
            feedback=pending.get("feedback"),
            topics_covered=pending.get("topics_covered", []),
        )

    max_questions = job.rubric.get("max_questions", 5)
    if len(existing_conversation) >= max_questions:
        raise HTTPException(
            status_code=400,
            detail="Maximum number of questions reached; please submit the interview",
        )

    resume_text = resolve_candidate_resume_text(str(candidate.id), candidate.resume)

    # Call Questioning Agent
    questioning_agent = get_questioning_agent()
    question_data = await questioning_agent.generate_next_question(
        interview_id=interview_id,
        job_id=interview.job_id,
        job_description=job.description,
        required_topics=job.rubric.get("required_topics", []),
        max_questions=max_questions,
        candidate_resume=resume_text,
        current_conversation=existing_conversation,
    )

    if not question_data:
        raise HTTPException(status_code=500, detail="Failed to generate question")

    new_turn = {
        "question_number": question_data["question_number"],
        "question": question_data["question"],
        "topic": question_data["topic"],
        "difficulty": question_data["difficulty"],
        "reasoning": question_data.get("reasoning"),
        "feedback": question_data.get("feedback"),
        "topics_covered": question_data.get("topics_covered", []),
        "answer": None,
    }
    updated_conversation = [*existing_conversation, new_turn]
    await update_conversation(db, interview_id, updated_conversation)
    await db.commit()

    return NextQuestionResponse(
        question_number=question_data["question_number"],
        question=question_data["question"],
        topic=question_data["topic"],
        difficulty=question_data["difficulty"],
        reasoning=question_data.get("reasoning"),
        feedback=question_data.get("feedback"),
        topics_covered=question_data.get("topics_covered", []),
    )


@router.post("/{interview_id}/answer", response_model=SubmitAnswerResponse)
async def submit_answer(
    interview_id: uuid.UUID,
    answer_data: AnswerSubmission,
    db: AsyncSession = Depends(get_db),
):
    """Submit an answer to the current question.

    Updates the conversation with the answer. Automatically checks if interview
    is complete (all questions answered and max_questions reached).

    Args:
        interview_id: Interview UUID.
        answer_data: Candidate's answer.
        db: Database session.

    Returns:
        SubmitAnswerResponse: Confirmation with whether more questions exist.

    Raises:
        HTTPException: If interview not found or no pending question.
    """
    interview = await get_interview_by_id(db, interview_id)
    if not interview:
        raise HTTPException(status_code=404, detail="Interview not found")

    if interview.status == InterviewStatus.PROCESSED:
        raise HTTPException(status_code=400, detail="Interview is already completed")

    # Find the last question in conversation (should be unanswered)
    if not interview.conversation:
        raise HTTPException(status_code=400, detail="No pending question")

    # Copy list so SQLAlchemy reliably detects JSON mutation
    conversation = [dict(q) for q in interview.conversation]
    last_question = conversation[-1]
    if last_question.get("answer") is not None:
        raise HTTPException(status_code=400, detail="All questions already answered")

    # Update the last question with the answer
    last_question["answer"] = answer_data.answer
    conversation[-1] = last_question

    await update_conversation(db, interview_id, conversation)
    await db.commit()

    # Check if interview is complete
    job = await get_job_by_id(db, interview.job_id)
    max_questions = job.rubric.get("max_questions", 5)
    has_next = len(conversation) < max_questions

    return SubmitAnswerResponse(
        interview_id=interview_id,
        question_number=last_question["question_number"],
        message="Answer recorded",
        has_next_question=has_next,
    )


@router.post("/{interview_id}/submit", response_model=InterviewResponse)
async def submit_interview(
    interview_id: uuid.UUID,
    background_tasks: BackgroundTasks,
    db: AsyncSession = Depends(get_db),
):
    """Submit completed interview for scoring (async background task).

    Sets status to PROCESSING immediately and returns without waiting for
    Scoring Agent. The agent will evaluate asynchronously and update the
    evaluation, score, and status to PROCESSED when complete.

    Args:
        interview_id: Interview UUID.
        background_tasks: FastAPI background tasks.
        db: Database session.

    Returns:
        InterviewResponse: Interview with status set to PROCESSING.

    Raises:
        HTTPException: If interview not found or not ready to submit.
    """
    interview = await get_interview_by_id(db, interview_id)
    if not interview:
        raise HTTPException(status_code=404, detail="Interview not found")

    if interview.status == InterviewStatus.PROCESSED:
        raise HTTPException(status_code=400, detail="Interview already processed")

    # Validate conversation is non-empty and all questions are answered
    if not interview.conversation:
        raise HTTPException(status_code=400, detail="Cannot submit an empty interview")

    for question in interview.conversation:
        if question.get("answer") is None:
            raise HTTPException(status_code=400, detail="All questions must be answered")

    # Set status to PROCESSING
    await update_interview_status(db, interview_id, InterviewStatus.PROCESSING)
    await db.commit()

    # Schedule background task to score the interview
    background_tasks.add_task(
        _score_interview_background,
        interview_id,
        interview.job_id,
        interview.conversation,
    )

    # Reload to return updated status
    interview = await get_interview_by_id(db, interview_id)

    return InterviewResponse(
        id=interview.id,
        candidate_id=interview.candidate_id,
        job_id=interview.job_id,
        conversation=interview.conversation,
        evaluation=interview.evaluation,
        score=interview.score,
        status=interview.status.value,
        created_at=interview.created_at.isoformat(),
    )


class TranscriptTurn(BaseModel):
    question: str
    answer: str | None = None
    topic: str | None = None


class InterviewResult(BaseModel):
    id: uuid.UUID
    candidate_id: uuid.UUID
    candidate_name: str
    conversation: list[TranscriptTurn]
    status: InterviewStatus
    score: float | None
    scores: dict[str, float] | None


@router.get("/job/{job_id}/results")
async def job_results(
    job_id: uuid.UUID,
    employer_id: uuid.UUID,
    db: AsyncSession = Depends(get_db),
) -> list[InterviewResult]:
    """Return scores and candidate-facing Q&A for all attempts on this employer's job."""
    rows = await db.execute(
        select(
            Interview.id,
            Interview.candidate_id,
            User.name.label("candidate_name"),
            Interview.conversation,
            Interview.status,
            Interview.score,
            Interview.evaluation["scores"].label("scores"),
        )
        .join(Interview.candidate)
        .join(Interview.job)
        .where(Interview.job_id == job_id, Job.employer_id == employer_id)
    )
    return [InterviewResult(**row) for row in rows.mappings()]


@router.get("/job/{job_id}/ranked", response_model=list[InterviewResponse])
async def get_ranked_interviews(
    job_id: uuid.UUID,
    limit: int = 100,
    offset: int = 0,
    db: AsyncSession = Depends(get_db),
):
    """Get processed interviews for a job, ranked by score (highest first).

    Returns only completed interviews ordered by score descending.

    Args:
        job_id: Job UUID.
        limit: Maximum number to return.
        offset: Number to skip.
        db: Database session.

    Returns:
        list[InterviewResponse]: Ranked interviews.
    """
    interviews = await get_ranked_interviews_by_job(
        db, job_id, limit=limit, offset=offset
    )

    return [
        InterviewResponse(
            id=interview.id,
            candidate_id=interview.candidate_id,
            job_id=interview.job_id,
            conversation=interview.conversation,
            evaluation=interview.evaluation,
            score=interview.score,
            status=interview.status.value,
            created_at=interview.created_at.isoformat(),
        )
        for interview in interviews
    ]


async def _score_interview_background(
    interview_id: uuid.UUID,
    job_id: uuid.UUID,
    conversation: list,
):
    """Background task to score an interview.

    Calls the Scoring Agent asynchronously and updates the database
    with evaluation, score, and status = PROCESSED.

    Args:
        interview_id: Interview UUID.
        job_id: Job UUID.
        conversation: Completed conversation with all answers.
    """
    from models.database import async_session_factory

    # Create a new session for the background task
    async with async_session_factory() as db:
        try:
            # Fetch fresh interview, job, and candidate data
            interview = await get_interview_by_id(db, interview_id)
            job = await get_job_by_id(db, job_id)

            if not interview or not job:
                return

            candidate = await get_user_by_id(db, interview.candidate_id)
            resume_text = ""
            if candidate and candidate.resume:
                try:
                    resume_text = resolve_candidate_resume_text(
                        str(candidate.id), candidate.resume
                    )
                except Exception as e:
                    logger.warning(
                        "Failed to resolve resume for candidate %s: %s",
                        candidate.id,
                        str(e),
                    )

            # Call Scoring Agent
            scoring_agent = get_scoring_agent()
            evaluation = await scoring_agent.score_interview(
                interview_id=interview_id,
                job_id=job_id,
                criteria=job.rubric.get("criteria", []),
                conversation=conversation,
                job_description=job.description,
                job_title=job.title,
                required_topics=job.rubric.get("required_topics", []),
                candidate_resume=resume_text,
            )

            if not evaluation:
                return

            # Extract weighted_total as score
            score = evaluation.get("weighted_total", 0.0)

            # Update interview with evaluation and score
            await update_interview_evaluation(db, interview_id, evaluation, score)
            await db.commit()

        except Exception:
            # Log error but don't raise in background task
            logger.exception("Error scoring interview %s", interview_id)
