"""Unit tests for custom candidate ranking and AI job draft generation."""

from __future__ import annotations

from datetime import datetime, timedelta
import os
import sys
from types import SimpleNamespace

import pytest

BACKEND_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

from models.interview import extract_criterion_score, sort_interviews_by_criterion
from services.agents import JobDraftAgent, JobDraftCriterion, JobDraftOutput


class _FakeStructuredRunnable:
    def __init__(self, output: object) -> None:
        self._output = output

    async def ainvoke(self, messages: list[object]) -> object:
        return self._output


class _FakeChatModel:
    def __init__(self, output: object) -> None:
        self._output = output

    def with_structured_output(self, schema: type) -> _FakeStructuredRunnable:
        return _FakeStructuredRunnable(self._output)


def _make_interview(
    name: str,
    score: float | None,
    scores_map: dict[str, float] | None,
    minutes_offset: int = 0,
):
    evaluation = {"scores": scores_map} if scores_map is not None else None
    return SimpleNamespace(
        id=name,
        score=score,
        evaluation=evaluation,
        created_at=datetime(2026, 1, 1, 12, 0, 0) + timedelta(minutes=minutes_offset),
    )


def test_extract_criterion_score_case_insensitive():
    interview = _make_interview("a", 85.0, {"Technical Skills": 92.5, "Communication": 78.0})
    assert extract_criterion_score(interview, "technical skills") == 92.5
    assert extract_criterion_score(interview, "Communication") == 78.0
    assert extract_criterion_score(interview, "Missing") is None


def test_sort_interviews_by_specific_criterion_and_overall():
    alice = _make_interview(
        "alice",
        88.0,
        {"Technical Skills": 75.0, "Communication": 95.0},
        minutes_offset=0,
    )
    bob = _make_interview(
        "bob",
        82.0,
        {"Technical Skills": 94.0, "Communication": 70.0},
        minutes_offset=1,
    )
    carol = _make_interview(
        "carol",
        79.0,
        {"Communication": 85.0},  # Missing Technical Skills
        minutes_offset=2,
    )

    by_overall = sort_interviews_by_criterion([bob, carol, alice], sort_by="overall", order="desc")
    assert [i.id for i in by_overall] == ["alice", "bob", "carol"]

    by_tech_desc = sort_interviews_by_criterion(
        [alice, bob, carol], sort_by="Technical Skills", order="desc"
    )
    assert [i.id for i in by_tech_desc] == ["bob", "alice", "carol"]

    by_comm_asc = sort_interviews_by_criterion(
        [alice, bob, carol], sort_by="communication", order="asc"
    )
    assert [i.id for i in by_comm_asc] == ["bob", "carol", "alice"]


@pytest.mark.asyncio
async def test_job_draft_agent_normalizes_weights_and_clamps_questions():
    fake_output = JobDraftOutput(
        title="Senior Backend Engineer",
        description="Build scalable APIs and distributed services.",
        criteria=[
            JobDraftCriterion(name="System Design", weight=3.0, max_score=100.0),
            JobDraftCriterion(name="Python & FastAPI", weight=5.0, max_score=100.0),
            JobDraftCriterion(name="Communication", weight=2.0, max_score=100.0),
        ],
        required_topics=["Python", "FastAPI", "PostgreSQL", "System Design"],
        max_questions=25,
    )
    agent = JobDraftAgent(llm=_FakeChatModel(fake_output))

    result = await agent.generate_draft(
        title="Backend Engineer",
        notes="Need FastAPI and distributed systems",
    )

    assert result["title"] == "Senior Backend Engineer"
    assert result["rubric"]["max_questions"] == 20
    assert result["rubric"]["required_topics"] == [
        "Python",
        "FastAPI",
        "PostgreSQL",
        "System Design",
    ]
    weights = [c["weight"] for c in result["rubric"]["criteria"]]
    assert pytest.approx(sum(weights), abs=1e-4) == 1.0
    assert weights == [0.3, 0.5, 0.2]
