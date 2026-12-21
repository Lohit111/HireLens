"""Exercise the real ORM and handlers without contacting a live database or model."""

import asyncio
from types import SimpleNamespace
from unittest.mock import AsyncMock

import pytest
from fastapi import BackgroundTasks, HTTPException
from pydantic import ValidationError
from sqlalchemy import create_engine
from sqlalchemy.orm import Session

from api import interviews, jobs
from models.database import Base
from models.enums import InterviewStatus, UserRole
from models.interview import Interview
from models.job import Job
from models.user import User


@pytest.mark.parametrize("count", [0, 21])
def test_invalid_question_limit(count):
    with pytest.raises(ValidationError):
        jobs.JobRubric(criteria=[], required_topics=[], max_questions=count)


@pytest.mark.parametrize("configured,expected", [(None, 5), (1, 1), (3, 3)])
def test_interview_lifecycle(monkeypatch, configured, expected):
    engine = create_engine("sqlite://")
    Base.metadata.create_all(engine)
    with Session(engine, expire_on_commit=False) as session:
        # Adapt the synchronous in-memory SQLite session to the async handlers.
        db = SimpleNamespace(add=session.add, **{
            name: AsyncMock(wraps=getattr(session, name))
            for name in ("execute", "scalar", "flush", "commit")
        })
        employer = User(name="Employer", email="e@example.org", role=UserRole.EMPLOYER)
        candidate = User(name="Candidate", email="c@example.org", role=UserRole.CANDIDATE)
        session.add_all([employer, candidate])
        session.commit()

        async def generate(**kwargs):
            assert kwargs["max_questions"] == expected
            number = len(kwargs["current_conversation"]) + 1
            return dict(question_number=number, question=f"Q{number}", topic="SQL",
                        difficulty="easy", feedback="Feedback", topics_covered=["SQL"])

        agent = SimpleNamespace(generate_next_question=AsyncMock(side_effect=generate))
        monkeypatch.setattr(interviews, "get_questioning_agent", lambda: agent)

        async def run():
            rubric = dict(criteria=[], required_topics=[])
            if configured is not None:
                rubric["max_questions"] = configured
            job = await jobs.create_job_posting(
                jobs.JobCreate(employer_id=employer.id, title="Engineer",
                               description="Demo", rubric=rubric),
                BackgroundTasks(), db,
            )
            session.expire_all()
            assert session.get(Job, job.id).rubric["max_questions"] == expected
            attempt = await interviews.start_interview(
                interviews.InterviewStart(candidate_id=candidate.id, job_id=job.id), db,
            )
            iid = attempt.id
            tasks = BackgroundTasks()
            for number in range(1, expected + 1):
                question = await interviews.get_next_question(iid, db)
                assert (question.question_number, question.max_questions) == (number, expected)
                assert await interviews.get_next_question(iid, db) == question
                assert session.get(Interview, iid).status == InterviewStatus.STARTED
                with pytest.raises(HTTPException):
                    await interviews.submit_answer(iid, interviews.AnswerSubmission(answer=" "), db)
                with pytest.raises(HTTPException):
                    await interviews.submit_interview(iid, tasks, db)
                result = await interviews.submit_answer(
                    iid, interviews.AnswerSubmission(answer=f"A{number}"), db,
                )
                assert result.has_next_question == (number < expected)
                session.expire_all()
                assert session.get(Interview, iid).status == InterviewStatus.STARTED
                if number < expected:
                    with pytest.raises(HTTPException):
                        await interviews.submit_interview(iid, tasks, db)

            assert agent.generate_next_question.await_count == expected
            assert not tasks.tasks
            submitted = await interviews.submit_interview(iid, tasks, db)
            assert submitted.status == "processing"
            assert submitted.conversation[-1]["answer"] == f"A{expected}"
            with pytest.raises(HTTPException):
                await interviews.submit_interview(iid, tasks, db)
            with pytest.raises(HTTPException):
                await interviews.get_next_question(iid, db)
            assert len(tasks.tasks) == 1

        asyncio.run(run())
