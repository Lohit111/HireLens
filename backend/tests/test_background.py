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
from services import adb, autofill, background, job_search
from services.agent_graphs import discovery
from services.application_links import save_application_link


def hierarchy(label="Full name", value="", password="false"):
    return f"""<hierarchy><node package="org.jobs" text="{label}"/>
    <node package="org.jobs" text="{value}" enabled="true" password="{password}"
        class="android.widget.EditText" focused="true" resource-id="input"/>
    </hierarchy>"""


def test_field_filter():
    assert adb.parse_field(hierarchy(), "org.jobs")["nearby"] == ["Full name"]
    assert not adb.parse_field(hierarchy(), "org.other")
    assert not adb.parse_field(hierarchy(value="typed"), "org.jobs")
    assert not adb.parse_field(hierarchy(password="true"), "org.jobs")
    for label in ["OTP", "credit card", "PIN", "oneTimeCode", "SSN", "bank account"]:
        assert not adb.parse_field(hierarchy(label), "org.jobs")


def test_browser_scope():
    link = "https://jobs.lever.co/demo/abc/apply"
    bar = '<node package="org.jobs" resource-id="org.jobs:id/url_bar" text="{}"/>'
    xml = hierarchy().replace("<hierarchy>", "<hierarchy>" + bar)
    assert adb.parse_field(xml.format(link), "org.jobs", link)
    assert adb.parse_field(xml.format("jobs.lever.co"), "org.jobs", link)
    for address in ["jobs.lever.co.evil.test", "jobs.lever.co/other", ""]:
        assert not adb.parse_field(xml.format(address), "org.jobs", link)
    assert not adb.parse_field(hierarchy(), "org.jobs", link)


@pytest.mark.asyncio
async def test_poll(monkeypatch):
    session = {"serial": "demo", "package": "org.jobs"}
    listener = autofill.Listener(uuid4())
    field = adb.parse_field(hierarchy(), "org.jobs")
    other = dict(field, hint="email")
    monkeypatch.setattr(adb, "connected", AsyncMock(side_effect=[False, True, True, True, True]))
    monkeypatch.setattr(adb, "focused_field", AsyncMock(side_effect=[
        field, None, field, other, other, other,
    ]))
    monkeypatch.setattr(adb, "inject", AsyncMock())
    monkeypatch.setattr(autofill, "load_candidate", AsyncMock(return_value={"name": "Sample"}))
    answer = autofill.Answer(value="Sample", should_fill=True)
    monkeypatch.setattr(autofill, "answer_for", AsyncMock(return_value=answer))
    await listener.poll(lambda: None)
    adb.connected.assert_not_called()
    for _ in range(3):
        await listener.poll(lambda: session)
    adb.inject.assert_not_called()
    for _ in range(2):
        await listener.poll(lambda: session)
    adb.inject.assert_awaited_once_with("demo", "Sample")
    assert autofill.answer_for.await_count == 2
    autofill.load_candidate.assert_awaited_once()


@pytest.mark.asyncio
async def test_revoked(monkeypatch):
    session = {"serial": "demo", "package": "org.jobs"}
    monkeypatch.setattr(adb, "connected", AsyncMock(return_value=True))
    monkeypatch.setattr(adb, "focused_field", AsyncMock(return_value={"hint": "name"}))
    monkeypatch.setattr(adb, "inject", AsyncMock())
    monkeypatch.setattr(autofill, "load_candidate", AsyncMock(return_value={"name": "Sample"}))

    async def revoke(*args):
        nonlocal session
        session = None
        return autofill.Answer(value="Sample", should_fill=True)

    monkeypatch.setattr(autofill, "answer_for", revoke)
    await autofill.Listener(uuid4()).poll(lambda: session)
    adb.inject.assert_not_called()


@pytest.mark.asyncio
async def test_adb_text(monkeypatch):
    monkeypatch.setattr(adb, "run", AsyncMock())
    await adb.inject("demo", "line\nbreak")
    await adb.inject("demo", "x%s")
    await adb.inject("demo", "Jane Doe & Co")
    adb.run.assert_awaited_once_with("-s", "demo", "shell", "input text 'Jane%sDoe%s&%sCo'")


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
    candidate = uuid4()
    monkeypatch.setattr(background, "ROOT", tmp_path)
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
            background.write_control(candidate, "discovery", {"id": "again"})
        if ticks >= 6:
            raise asyncio.CancelledError

    monkeypatch.setattr(background.asyncio, "sleep", step)
    with pytest.raises(asyncio.CancelledError):
        await background.discovery_loop(candidate)
    assert search.await_count == 2
    search.assert_awaited_with("Updated")


@pytest.mark.asyncio
async def test_lifespan_and_controls(monkeypatch, tmp_path):
    monkeypatch.setenv("HIRELENS_CANDIDATE_ID", str(uuid4()))
    monkeypatch.setattr(background, "ROOT", tmp_path)
    monkeypatch.setattr(main, "init_db", AsyncMock())
    monkeypatch.setattr(main, "dispose_engine", AsyncMock())
    monkeypatch.setattr(main, "initialize_firebase", lambda: True)
    monkeypatch.setattr(background, "load_candidate", AsyncMock(return_value=None))
    async with main.lifespan(main.app), background.background_workers():
        await asyncio.sleep(0.05)
        background.load_candidate.assert_awaited_once()
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=main.app),
                                     base_url="http://test") as client:
            assert not any("autofill" in route.path for route in main.app.routes)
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
    monkeypatch.setattr(background, "ROOT", tmp_path)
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
