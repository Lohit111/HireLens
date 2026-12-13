"""Unit tests for the LangGraph ScoringAgent and background scoring wiring."""

from __future__ import annotations

import os
import sys
import uuid
from types import SimpleNamespace
from unittest.mock import AsyncMock, MagicMock, patch

import pytest
from fastapi import BackgroundTasks, HTTPException

BACKEND_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

from services.agent_graphs.scoring import CriterionScore, ScoringLLMOutput
from services.agents import ScoringAgent


class _FakeStructuredRunnable:
    def __init__(self, queue: list[object], recorded_calls: list[list[object]]) -> None:
        self._queue = queue
        self._recorded_calls = recorded_calls

    async def ainvoke(self, messages: list[object]) -> object:
        self._recorded_calls.append(messages)
        if not self._queue:
            raise AssertionError("No fake LLM output queued for call")
        return self._queue.pop(0)


class _FakeChatModel:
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
async def test_scoring_computes_deterministic_weighted_total_with_mixed_max_scores() -> None:
    fake_llm = _FakeChatModel(
        {
            ScoringLLMOutput: [
                ScoringLLMOutput(
                    criterion_scores=[
                        CriterionScore(
                            name="Technical Depth",
                            score=8.0,  # 8/10 = 80%
                            rationale="Explained async pooling and transaction isolation well.",
                        ),
                        CriterionScore(
                            name="Communication",
                            score=95.0,  # 95/100 = 95%
                            rationale="Clear, concise structure.",
                        ),
                    ],
                    feedback="Strong technical clarity; mention failure modes explicitly.",
                    summary="Solid backend candidate with strong fundamentals.",
                    strengths=["Async FastAPI patterns", "Clear communication"],
                    weaknesses=["Light on edge-case failure recovery"],
                )
            ]
        }
    )
    agent = ScoringAgent(llm=fake_llm)

    result = await agent.score_interview(
        interview_id=uuid.uuid4(),
        job_id=uuid.uuid4(),
        criteria=[
            {"name": "Technical Depth", "weight": 0.6, "max_score": 10},
            {"name": "Communication", "weight": 0.4, "max_score": 100},
        ],
        conversation=[
            {
                "question_number": 1,
                "question": "Explain async DB pooling.",
                "topic": "PostgreSQL",
                "difficulty": "medium",
                "answer": "I configure pool_size and max_overflow with asyncpg.",
            }
        ],
        job_description="Backend Engineer",
    )

    assert result is not None
    assert result["scores"] == {"Technical Depth": 8.0, "Communication": 95.0}
    # (80 * 0.6) + (95 * 0.4) = 48 + 38 = 86.0
    assert result["weighted_total"] == 86.0
    assert "Strong technical clarity" in result["feedback"]
    assert len(result["strengths"]) == 2
    assert len(result["weaknesses"]) == 1


@pytest.mark.asyncio
async def test_scoring_normalizes_percentage_weights_and_clamps_scores() -> None:
    fake_llm = _FakeChatModel(
        {
            ScoringLLMOutput: [
                ScoringLLMOutput(
                    criterion_scores=[
                        CriterionScore(
                            name="problem solving",  # lowercase verifies case-insensitive match
                            score=120.0,  # exceeds max_score=100 -> clamped to 100
                            rationale="Excellent breakdown.",
                        ),
                        CriterionScore(
                            name="System Design",
                            score=50.0,
                            rationale="Basic caching only.",
                        ),
                    ],
                    feedback="Great problem solving; deepen distributed systems knowledge.",
                    summary="Promising mid-level engineer.",
                    strengths=["Structured problem solving"],
                    weaknesses=["Distributed caching trade-offs"],
                )
            ]
        }
    )
    agent = ScoringAgent(llm=fake_llm)

    result = await agent.score_interview(
        interview_id=uuid.uuid4(),
        job_id=uuid.uuid4(),
        criteria=[
            {"name": "Problem Solving", "weight": 60, "max_score": 100},
            {"name": "System Design", "weight": 40, "max_score": 100},
        ],
        conversation=[
            {
                "question_number": 1,
                "question": "Design a rate limiter.",
                "topic": "System Design",
                "difficulty": "hard",
                "answer": "I would use Redis sliding window counters.",
            }
        ],
    )

    assert result is not None
    assert result["scores"] == {"Problem Solving": 100.0, "System Design": 50.0}
    # (100 * 0.6) + (50 * 0.4) = 60 + 20 = 80.0
    assert result["weighted_total"] == 80.0


@pytest.mark.asyncio
async def test_scoring_retries_when_criterion_missing() -> None:
    fake_llm = _FakeChatModel(
        {
            ScoringLLMOutput: [
                # First response omits System Design
                ScoringLLMOutput(
                    criterion_scores=[
                        CriterionScore(
                            name="Python",
                            score=80.0,
                            rationale="Good Python fundamentals.",
                        )
                    ],
                    feedback="Good Python.",
                    summary="Good.",
                    strengths=["Python"],
                    weaknesses=[],
                ),
                # Second response includes both
                ScoringLLMOutput(
                    criterion_scores=[
                        CriterionScore(name="Python", score=80.0, rationale="Good."),
                        CriterionScore(name="System Design", score=70.0, rationale="Decent."),
                    ],
                    feedback="Good Python and solid design basics.",
                    summary="Solid candidate.",
                    strengths=["Python"],
                    weaknesses=["Scalability depth"],
                ),
            ]
        }
    )
    agent = ScoringAgent(llm=fake_llm)

    result = await agent.score_interview(
        interview_id=uuid.uuid4(),
        job_id=uuid.uuid4(),
        criteria=[
            {"name": "Python", "weight": 0.5, "max_score": 100},
            {"name": "System Design", "weight": 0.5, "max_score": 100},
        ],
        conversation=[
            {
                "question_number": 1,
                "question": "Explain GIL and scaling.",
                "topic": "Python",
                "difficulty": "medium",
                "answer": "Use multiprocessing or async IO.",
            }
        ],
    )

    assert result is not None
    assert result["weighted_total"] == 75.0
    assert len(fake_llm.calls_by_schema[ScoringLLMOutput]) == 2


@pytest.mark.asyncio
async def test_scoring_returns_none_for_empty_conversation() -> None:
    agent = ScoringAgent(llm=_FakeChatModel({}))
    result = await agent.score_interview(
        interview_id=uuid.uuid4(),
        job_id=uuid.uuid4(),
        criteria=[{"name": "Python", "weight": 1.0, "max_score": 100}],
        conversation=[],
    )
    assert result is None


@pytest.mark.asyncio
async def test_submit_rejects_empty_conversation_and_background_updates_db() -> None:
    from api.interviews import _score_interview_background, submit_interview
    from models.enums import InterviewStatus

    interview_id = uuid.uuid4()
    job_id = uuid.uuid4()
    candidate_id = uuid.uuid4()

    empty_interview = SimpleNamespace(
        id=interview_id,
        job_id=job_id,
        candidate_id=candidate_id,
        status=InterviewStatus.STARTED,
        conversation=[],
    )

    with patch("api.interviews.get_interview_by_id", AsyncMock(return_value=empty_interview)):
        with pytest.raises(HTTPException) as exc:
            await submit_interview(
                interview_id=interview_id,
                background_tasks=BackgroundTasks(),
                db=AsyncMock(),
            )
        assert exc.value.status_code == 400

    # Background task saves evaluation, score, and sets PROCESSED
    full_conv = [
        {
            "question_number": 1,
            "question": "Explain FastAPI.",
            "topic": "FastAPI",
            "difficulty": "easy",
            "answer": "FastAPI uses ASGI and Pydantic.",
        }
    ]
    interview = SimpleNamespace(
        id=interview_id,
        job_id=job_id,
        candidate_id=candidate_id,
        status=InterviewStatus.PROCESSING,
        conversation=full_conv,
    )
    job = SimpleNamespace(
        id=job_id,
        title="Senior Backend Engineer",
        description="Backend Engineer building Python services",
        rubric={
            "criteria": [{"name": "FastAPI", "weight": 1.0, "max_score": 100}],
            "required_topics": ["FastAPI", "PostgreSQL"],
        },
    )
    candidate = SimpleNamespace(
        id=candidate_id,
        resume="Built FastAPI payment microservices.",
    )

    mock_db = AsyncMock()

    class _SessionCtx:
        async def __aenter__(self):
            return mock_db

        async def __aexit__(self, exc_type, exc, tb):
            return False

    fake_eval = {
        "scores": {"FastAPI": 90.0},
        "weighted_total": 90.0,
        "feedback": "Great answer.",
        "summary": "Strong FastAPI skills.",
        "strengths": ["ASGI knowledge"],
        "weaknesses": [],
    }
    mock_agent = MagicMock()
    mock_agent.score_interview = AsyncMock(return_value=fake_eval)
    mock_update_eval = AsyncMock()

    with (
        patch("models.database.async_session_factory", return_value=_SessionCtx()),
        patch("api.interviews.get_interview_by_id", AsyncMock(return_value=interview)),
        patch("api.interviews.get_job_by_id", AsyncMock(return_value=job)),
        patch("api.interviews.get_user_by_id", AsyncMock(return_value=candidate)),
        patch("api.interviews.get_scoring_agent", return_value=mock_agent),
        patch("api.interviews.update_interview_evaluation", mock_update_eval),
    ):
        await _score_interview_background(interview_id, job_id, full_conv)

    mock_agent.score_interview.assert_awaited_once_with(
        interview_id=interview_id,
        job_id=job_id,
        criteria=[{"name": "FastAPI", "weight": 1.0, "max_score": 100}],
        conversation=full_conv,
        job_description="Backend Engineer building Python services",
        job_title="Senior Backend Engineer",
        required_topics=["FastAPI", "PostgreSQL"],
        candidate_resume="Built FastAPI payment microservices.",
    )
    mock_update_eval.assert_awaited_once_with(mock_db, interview_id, fake_eval, 90.0)
    mock_db.commit.assert_awaited_once()


@pytest.mark.asyncio
async def test_scoring_prompt_includes_turn_intent_feedback_and_resume_context() -> None:
    fake_llm = _FakeChatModel(
        {
            ScoringLLMOutput: [
                ScoringLLMOutput(
                    criterion_scores=[
                        CriterionScore(
                            name="Architecture",
                            score=85.0,
                            rationale="Good trade-off for stated scale.",
                        )
                    ],
                    feedback="Solid contextual judgment.",
                    summary="Strong pragmatic engineer.",
                    strengths=["Pragmatic architecture"],
                    weaknesses=[],
                )
            ]
        }
    )
    agent = ScoringAgent(llm=fake_llm)

    await agent.score_interview(
        interview_id=uuid.uuid4(),
        job_id=uuid.uuid4(),
        criteria=[{"name": "Architecture", "weight": 1.0, "max_score": 100}],
        conversation=[
            {
                "question_number": 2,
                "question": "Why SQLite for your MVP?",
                "topic": "Databases",
                "difficulty": "medium",
                "reasoning": "Testing pragmatic DB sizing based on resume project.",
                "feedback": "Good overview of your college project.",
                "answer": "Single-node SQLite avoided ops overhead for 50 daily users.",
            }
        ],
        job_description="Early-stage startup backend role.",
        job_title="Backend Engineer",
        required_topics=["Databases", "APIs"],
        candidate_resume="Built a campus food app for 50 daily users using SQLite.",
    )

    sent_messages = fake_llm.calls_by_schema[ScoringLLMOutput][0]
    human_text = sent_messages[1].content
    assert "Job Title: Backend Engineer" in human_text
    assert "Required Topics: Databases, APIs" in human_text
    assert "Built a campus food app for 50 daily users using SQLite." in human_text
    assert "Interviewer Intent: Testing pragmatic DB sizing based on resume project." in human_text
    assert "Guidance Given Before Question: Good overview of your college project." in human_text

