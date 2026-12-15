import os
from uuid import uuid4

import httpx
import pytest
from sqlalchemy import text
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

import main
from models import Base, Interview, InterviewStatus, Job, User, UserRole, database


@pytest.mark.asyncio
@pytest.mark.skipif(not os.getenv("TEST_DATABASE_URL"), reason="requires test PostgreSQL")
async def test_employer_results(monkeypatch):
    schema = "test_rankings_" + uuid4().hex
    engine = create_async_engine(os.environ["TEST_DATABASE_URL"],
                                 connect_args={"server_settings": {"search_path": schema}})
    factory = async_sessionmaker(engine)
    monkeypatch.setattr(database, "async_session_factory", factory)
    owner, job_id, other = uuid4(), uuid4(), uuid4()
    try:
        async with engine.begin() as conn:
            await conn.execute(text(f"CREATE SCHEMA {schema}"))
            await conn.run_sync(Base.metadata.create_all)
        async with factory.begin() as db:
            db.add(User(id=owner, role=UserRole.EMPLOYER, name="Owner", email="owner@example.org"))
            for job in (job_id, other):
                db.add(Job(id=job, employer_id=owner, title="Demo", description="Demo", rubric={}))
            for i in range(102):
                candidate = uuid4()
                db.add(User(id=candidate, role=UserRole.CANDIDATE, name=f"Applicant {i}",
                            email=f"candidate{i}@example.org"))
                db.add(Interview(
                    job_id=other if i == 101 else job_id, candidate_id=candidate,
                    status=InterviewStatus.PROCESSED if i else InterviewStatus.PROCESSING,
                    score=85 if i else None, evaluation={"scores": {"Testing": 9}} if i else None,
                    conversation=[{"question": "Explain", "answer": str(i), "reasoning": "internal"}],
                ))
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=main.app),
                                     base_url="http://test") as client:
            url = f"/api/interviews/job/{job_id}/results?employer_id="
            assert (await client.get(url + str(uuid4()))).json() == []
            response = await client.get(url + str(owner))
            assert response.status_code == 200
            results = {row["candidate_name"]: row for row in response.json()}
            assert len(results) == 101
            assert results["Applicant 0"]["score"] is None
            assert results["Applicant 1"]["scores"] == {"Testing": 9}
            turn = results["Applicant 1"]["conversation"][0]
            assert turn["answer"] == "1" and "reasoning" not in turn
    finally:
        async with engine.begin() as conn:
            await conn.execute(text(f"DROP SCHEMA IF EXISTS {schema} CASCADE"))
        await engine.dispose()
