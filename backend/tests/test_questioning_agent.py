"""Unit tests for the LangGraph QuestioningAgent and interview endpoint wiring."""

from __future__ import annotations

import io
import os
import sys
import uuid
from types import SimpleNamespace
from unittest.mock import AsyncMock, MagicMock, patch

import pytest

# Ensure backend/ is on sys.path when running pytest from workspace root or backend/
BACKEND_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

from services.agent_graphs.questioning import AnswerAssessment, QuestionOutput
from services.agents import QuestioningAgent
from services.storage import extract_text_from_pdf, resolve_candidate_resume_text


class _FakeStructuredRunnable:
    """Minimal async runnable returning queued Pydantic outputs."""

    def __init__(self, queue: list[object], recorded_calls: list[list[object]]) -> None:
        self._queue = queue
        self._recorded_calls = recorded_calls

    async def ainvoke(self, messages: list[object]) -> object:
        self._recorded_calls.append(messages)
        if not self._queue:
            raise AssertionError("No fake LLM output queued for call")
        return self._queue.pop(0)


class _FakeChatModel:
    """Fake chat model supporting `.with_structured_output(schema)`."""

    def __init__(self, responses_by_schema: dict[type, list[object]]) -> None:
        self._responses_by_schema = {k: list(v) for k, v in responses_by_schema.items()}
        self.calls_by_schema: dict[type, list[list[object]]] = {}

    def with_structured_output(self, schema: type) -> _FakeStructuredRunnable:
        self.calls_by_schema.setdefault(schema, [])
        return _FakeStructuredRunnable(
            self._responses_by_schema.setdefault(schema, []),
            self.calls_by_schema[schema],
        )


@pytest.mark.asyncio
async def test_initial_question_is_introductory_easy_and_uses_resume() -> None:
    fake_llm = _FakeChatModel(
        {
            QuestionOutput: [
                QuestionOutput(
                    question_number=1,
                    question=(
                        "Welcome! I saw your FastAPI payment gateway project on your resume. "
                        "Could you walk me through how you designed those Python APIs?"
                    ),
                    topic="Python & FastAPI",
                    difficulty="hard",  # Should be forced to 'easy' for introductory Q1
                    reasoning="Warm introductory question grounded in the candidate's resume.",
                )
            ]
        }
    )
    agent = QuestioningAgent(llm=fake_llm)

    result = await agent.generate_next_question(
        interview_id=uuid.uuid4(),
        job_id=uuid.uuid4(),
        job_description="Backend Engineer building Python/FastAPI microservices.",
        required_topics=["Python & FastAPI", "Databases", "System Design"],
        max_questions=5,
        candidate_resume="Built a FastAPI payment gateway processing 10k req/min.",
        current_conversation=[],
    )

    assert result is not None
    assert result["question_number"] == 1
    assert result["topic"] == "Python & FastAPI"
    assert result["difficulty"] == "easy"
    assert "FastAPI" in result["question"]
    assert result["topics_covered"] == ["Python & FastAPI"]
    assert result["feedback"] is None
    # Q1 skips AnswerAssessment node
    assert AnswerAssessment not in fake_llm.calls_by_schema


@pytest.mark.asyncio
async def test_follow_up_adapts_difficulty_gives_feedback_and_marks_topics() -> None:
    fake_llm = _FakeChatModel(
        {
            AnswerAssessment: [
                AnswerAssessment(
                    answer_quality="strong",
                    performance_level="strong",
                    topics_addressed_in_answer=["Databases"],
                    should_follow_up=True,
                    target_topic="Databases",
                    target_difficulty="medium",
                    constructive_feedback=(
                        "Great explanation of async connection pooling; also consider "
                        "how you monitor slow queries under load."
                    ),
                    planning_notes="Probe transaction boundaries and indexing choices they mentioned.",
                )
            ],
            QuestionOutput: [
                QuestionOutput(
                    question_number=2,
                    question=(
                        "Great explanation of async connection pooling; monitoring slow queries "
                        "under load is also helpful here. You mentioned PostgreSQL indexing—how "
                        "would you diagnose and optimize a slow join query?"
                    ),
                    topic="databases",  # Lowercase to verify normalization to 'Databases'
                    difficulty="medium",
                    reasoning="Candidate answered strongly and naturally brought up PostgreSQL.",
                )
            ],
        }
    )
    agent = QuestioningAgent(llm=fake_llm)

    result = await agent.generate_next_question(
        interview_id=uuid.uuid4(),
        job_id=uuid.uuid4(),
        job_description="Backend Engineer",
        required_topics=["Python & FastAPI", "Databases", "System Design"],
        max_questions=5,
        candidate_resume="Senior Python developer with PostgreSQL experience.",
        current_conversation=[
            {
                "question_number": 1,
                "question": "Walk me through your FastAPI background.",
                "topic": "Python & FastAPI",
                "difficulty": "easy",
                "answer": "I used FastAPI with asyncpg and PostgreSQL connection pooling and indexing.",
            }
        ],
    )

    assert result is not None
    assert result["question_number"] == 2
    assert result["topic"] == "Databases"
    assert result["difficulty"] == "medium"
    assert result["feedback"] is not None
    assert "connection pooling" in result["feedback"]
    assert set(result["topics_covered"]) == {"Python & FastAPI", "Databases"}


@pytest.mark.asyncio
async def test_validation_retries_on_off_rubric_topic_or_duplicate_question() -> None:
    prior_q = "Tell me about your experience with FastAPI."
    fake_llm = _FakeChatModel(
        {
            AnswerAssessment: [
                AnswerAssessment(
                    answer_quality="moderate",
                    performance_level="adequate",
                    topics_addressed_in_answer=[],
                    should_follow_up=False,
                    target_topic="Databases",
                    target_difficulty="medium",
                    constructive_feedback="Good start; try adding concrete metrics next time.",
                    planning_notes="Explore database schema design.",
                )
            ],
            QuestionOutput: [
                # First attempt duplicates prior question and uses invalid topic
                QuestionOutput(
                    question_number=2,
                    question=prior_q,
                    topic="UnknownTopic",
                    difficulty="medium",
                    reasoning="Initial attempt",
                ),
                # Second attempt succeeds
                QuestionOutput(
                    question_number=2,
                    question="Good start—metrics help a lot. How do you structure PostgreSQL migrations?",
                    topic="Databases",
                    difficulty="medium",
                    reasoning="Transitions to uncovered Databases topic at medium difficulty.",
                ),
            ],
        }
    )
    agent = QuestioningAgent(llm=fake_llm)

    result = await agent.generate_next_question(
        interview_id=uuid.uuid4(),
        job_id=uuid.uuid4(),
        job_description="Backend Engineer",
        required_topics=["Python & FastAPI", "Databases"],
        max_questions=5,
        candidate_resume="",
        current_conversation=[
            {
                "question_number": 1,
                "question": prior_q,
                "topic": "Python & FastAPI",
                "difficulty": "easy",
                "answer": "I built several REST services.",
            }
        ],
    )

    assert result is not None
    assert result["question_number"] == 2
    assert result["topic"] == "Databases"
    assert len(fake_llm.calls_by_schema[QuestionOutput]) == 2


@pytest.mark.asyncio
async def test_returns_none_when_max_questions_reached() -> None:
    fake_llm = _FakeChatModel({})
    agent = QuestioningAgent(llm=fake_llm)

    result = await agent.generate_next_question(
        interview_id=uuid.uuid4(),
        job_id=uuid.uuid4(),
        job_description="Backend Engineer",
        required_topics=["Python & FastAPI"],
        max_questions=1,
        candidate_resume="",
        current_conversation=[
            {
                "question_number": 1,
                "question": "Tell me about your Python work.",
                "topic": "Python & FastAPI",
                "difficulty": "easy",
                "answer": "5 years of Python.",
            }
        ],
    )

    assert result is None


def test_resolve_candidate_resume_text_handles_plain_text_and_missing() -> None:
    assert resolve_candidate_resume_text("u1", None) == ""
    assert resolve_candidate_resume_text("u1", "Experienced Python engineer") == "Experienced Python engineer"
    assert extract_text_from_pdf(b"not-a-valid-pdf") == ""


@pytest.mark.asyncio
async def test_get_next_question_persists_question_and_is_idempotent() -> None:
    from api.interviews import get_next_question
    from models.enums import InterviewStatus

    interview_id = uuid.uuid4()
    job_id = uuid.uuid4()
    candidate_id = uuid.uuid4()

    interview = SimpleNamespace(
        id=interview_id,
        job_id=job_id,
        candidate_id=candidate_id,
        status=InterviewStatus.STARTED,
        conversation=[],
    )
    job = SimpleNamespace(
        id=job_id,
        description="Backend Engineer",
        rubric={"required_topics": ["Python"], "max_questions": 3},
    )
    candidate = SimpleNamespace(id=candidate_id, resume="Python dev resume text")

    mock_db = AsyncMock()
    mock_agent = MagicMock()
    mock_agent.generate_next_question = AsyncMock(
        return_value={
            "question_number": 1,
            "question": "Welcome! Walk me through your Python background.",
            "topic": "Python",
            "difficulty": "easy",
            "reasoning": "Warm intro.",
            "feedback": None,
            "topics_covered": ["Python"],
        }
    )

    saved_conversations: list[list[dict]] = []

    async def fake_update_conversation(db, iid, conv):
        saved_conversations.append(conv)
        interview.conversation = conv
        return interview

    async def fake_update_status(db, iid, status):
        interview.status = status
        return interview

    with (
        patch("api.interviews.get_interview_by_id", AsyncMock(return_value=interview)),
        patch("api.interviews.get_job_by_id", AsyncMock(return_value=job)),
        patch("api.interviews.get_user_by_id", AsyncMock(return_value=candidate)),
        patch("api.interviews.update_interview_status", fake_update_status),
        patch("api.interviews.update_conversation", fake_update_conversation),
        patch("api.interviews.get_questioning_agent", return_value=mock_agent),
    ):
        resp1 = await get_next_question(interview_id=interview_id, db=mock_db)
        assert resp1.question_number == 1
        assert interview.status == InterviewStatus.PROCESSING
        assert len(saved_conversations) == 1
        assert saved_conversations[0][0]["answer"] is None

        # Calling next-question again before answering returns pending question idempotently
        resp2 = await get_next_question(interview_id=interview_id, db=mock_db)
        assert resp2.question == resp1.question
        assert mock_agent.generate_next_question.await_count == 1

