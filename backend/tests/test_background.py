import asyncio
import os
from unittest.mock import AsyncMock, MagicMock
from uuid import uuid4

import httpx
import pytest
from sqlalchemy import text
from sqlalchemy.ext.asyncio import create_async_engine

import main
from models import database
from services import worker_control as control
from services.discovery_agent import background, discovery, job_search
from services.discovery_agent.application_links import save_application_link


@pytest.mark.asyncio
async def test_discover(monkeypatch):
    url = f"https://jobs.lever.co/demo/{uuid4()}"
    monkeypatch.delenv("BRAVE_SEARCH_API_KEY", raising=False)
    monkeypatch.setenv("LEVER_BOARDS", "demo")

    def respond(request):
        assert request.url.host == "api.lever.co"
        if request.url.path.endswith("/demo"):
            return httpx.Response(200, json=[{"text": "Developer", "hostedUrl": url}])
        return httpx.Response(200, json={
            "text": "Developer", "descriptionPlain": "Python", "applyUrl": url + "/apply",
        })

    client = httpx.AsyncClient(transport=httpx.MockTransport(respond))
    assert not await job_search.fetch_posting(client, "http://localhost/test")
    monkeypatch.setattr(httpx, "AsyncClient", lambda **kwargs: client)
    model = MagicMock()
    model.with_structured_output.return_value.ainvoke = AsyncMock(side_effect=[
        discovery.SearchPlan(roles=["Developer"]), discovery.Relevant(indices=[0, 99]),
    ])
    monkeypatch.setattr(discovery, "get_gemini_chat_model", lambda **kw: model)
    monkeypatch.setattr(discovery, "save_application_link", AsyncMock())
    await discovery.discover("Python experience")
    discovery.save_application_link.assert_awaited_once_with(url + "/apply")
    for invalid in ["javascript:run()", "no URL", "https://user:pass@example.com"]:
        assert await save_application_link(invalid) == "invalid"


@pytest.mark.asyncio
async def test_discovery_waits_then_requires_new_request(monkeypatch, tmp_path):
    monkeypatch.setenv("HIRELENS_DISCOVERY_ON_STARTUP", "true")
    candidate = uuid4()
    monkeypatch.setattr(control, "ROOT", tmp_path)
    profile = AsyncMock(side_effect=[None, {"resume": ""}, {"resume": "First"},
                                    {"resume": "Updated"}])
    search = AsyncMock()
    monkeypatch.setattr(background, "load_candidate", profile)
    monkeypatch.setattr(background, "discover", search)
    ticks = 0

    async def step(seconds):
        nonlocal ticks
        ticks += 1
        if ticks <= 2:
            search.assert_not_awaited()
        if ticks == 5:
            search.assert_awaited_once_with("First")
            control.write_control(candidate, "discovery", {"id": "again"})
        if ticks >= 6:
            raise asyncio.CancelledError

    monkeypatch.setattr(background.asyncio, "sleep", step)
    with pytest.raises(asyncio.CancelledError):
        await background.discovery_loop(candidate)
    assert search.await_count == 2
    search.assert_awaited_with("Updated")


@pytest.mark.asyncio
@pytest.mark.parametrize("existing", [False, True])
async def test_manual_discovery_ignores_startup_and_old_requests(monkeypatch, tmp_path, existing):
    monkeypatch.delenv("HIRELENS_DISCOVERY_ON_STARTUP", raising=False)
    monkeypatch.setattr(control, "ROOT", tmp_path)
    candidate = uuid4()
    if existing:
        control.write_control(candidate, "discovery", {"id": "previous"})
    monkeypatch.setattr(background, "load_candidate", AsyncMock(return_value={"resume": "CV"}))
    monkeypatch.setattr(background, "discover", AsyncMock())
    ticks = 0

    async def step(seconds):
        nonlocal ticks
        ticks += 1
        if ticks == 2:
            background.load_candidate.assert_not_awaited()
            control.write_control(candidate, "discovery", {"id": "new"})
        if ticks == 4:
            raise asyncio.CancelledError

    monkeypatch.setattr(background.asyncio, "sleep", step)
    with pytest.raises(asyncio.CancelledError):
        await background.discovery_loop(candidate)
    background.discover.assert_awaited_once_with("CV")


@pytest.mark.asyncio
async def test_lifespan_and_controls(monkeypatch, tmp_path):
    monkeypatch.setenv("HIRELENS_DISCOVERY_ON_STARTUP", "false")
    monkeypatch.setenv("HIRELENS_CANDIDATE_ID", str(uuid4()))
    monkeypatch.setattr(control, "ROOT", tmp_path)
    monkeypatch.setattr(main, "init_db", AsyncMock())
    monkeypatch.setattr(main, "dispose_engine", AsyncMock())
    monkeypatch.setattr(main, "initialize_firebase", lambda: True)
    monkeypatch.setattr(background, "load_candidate", AsyncMock(return_value=None))
    async with main.lifespan(main.app), background.background_workers():
        await asyncio.sleep(0.05)
        background.load_candidate.assert_not_awaited()
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=main.app),
                                     base_url="http://test") as client:
            assert not any(t.get_name() == "autofill" for t in asyncio.all_tasks())
            assert (await client.post("/api/background/discovery")).status_code == 202
            assert (await client.get("/health")).status_code == 200
    main.dispose_engine.assert_awaited_once()
    assert not any(t.get_name() in {"discovery", "autofill"} for t in asyncio.all_tasks())


@pytest.mark.asyncio
@pytest.mark.skipif(not os.getenv("TEST_DATABASE_URL"), reason="requires test PostgreSQL")
async def test_postgres_lifespan(monkeypatch, tmp_path):
    schema = "hirelens_test_" + uuid4().hex
    engine = create_async_engine(os.environ["TEST_DATABASE_URL"],
                                 connect_args={"server_settings": {"search_path": schema}})
    monkeypatch.setattr(database, "engine", engine)
    monkeypatch.setattr(database, "async_session_factory", None)
    monkeypatch.setattr(control, "ROOT", tmp_path)
    monkeypatch.setenv("HIRELENS_CANDIDATE_ID", str(uuid4()))
    monkeypatch.setattr(main, "initialize_firebase", lambda: True)
    async with engine.begin() as conn:
        await conn.execute(text(f"CREATE SCHEMA {schema}"))
    try:
        async with main.lifespan(main.app):
            url = "https://example.org/apply"
            assert sorted(await asyncio.gather(save_application_link(url),
                                               save_application_link(url))) == ["duplicate", "saved"]
            assert (await main.health_check())["status"] == "ok"
            async with httpx.AsyncClient(transport=httpx.ASGITransport(app=main.app),
                                         base_url="http://test") as client:
                path = "/api/background/external-jobs"
                jobs = (await client.get(path)).json()
                assert jobs == [url]
            tasks = {t.get_name() for t in asyncio.all_tasks()}
            assert "discovery" in tasks and "autofill" not in tasks
        assert database.engine is None
    finally:
        async with engine.begin() as conn:
            await conn.execute(text(f"DROP SCHEMA {schema} CASCADE"))
        await engine.dispose()
