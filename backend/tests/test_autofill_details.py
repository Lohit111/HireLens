import os
from uuid import uuid4

import httpx
import pytest
from sqlalchemy import text
from sqlalchemy.ext.asyncio import create_async_engine

import main
from models import database
from services.candidate import load_candidate


@pytest.mark.asyncio
@pytest.mark.skipif(not os.getenv("TEST_DATABASE_URL"), reason="requires test PostgreSQL")
async def test_autofill_notes(monkeypatch):
    schema = "test_notes_" + uuid4().hex
    engine = create_async_engine(os.environ["TEST_DATABASE_URL"],
                                 connect_args={"server_settings": {"search_path": schema}})
    monkeypatch.setattr(database, "engine", engine)
    monkeypatch.setattr(database, "async_session_factory", None)
    async with engine.begin() as conn:
        await conn.execute(text(f"CREATE SCHEMA {schema}"))
    try:
        await database.init_db()
        async with engine.begin() as conn:
            await conn.execute(text("ALTER TABLE users DROP COLUMN additional_info"))
        await database.init_db()
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=main.app),
                                     base_url="http://test/api/users/") as client:
            for role in ("employer", "candidate"):
                response = await client.post("register", json={
                    "name": "Test", "email": f"{role}@example.org", "role": role,
                })
                user_id = response.json()["id"]
                path = f"{user_id}/autofill-details"
                if role == "employer":
                    assert (await client.get(path)).status_code == 404
            assert (await client.get(path)).json() == {"additional_info": None}
            notes = {"additional_info": ("Available next month\n" * 3000).strip()}
            assert (await client.patch(path, json=notes)).json() == notes
            await database.init_db()
            assert (await client.get(path)).json() == notes
            assert "additional_info" not in (await client.get("candidate@example.org")).json()
            assert "additional_info" not in await load_candidate(user_id)
            profile = await load_candidate(user_id, for_autofill=True)
            assert profile["additional_info"] == notes["additional_info"]
            await client.patch(path, json={"additional_info": "   "})
            assert (await client.get(path)).json() == {"additional_info": None}
    finally:
        async with engine.begin() as conn:
            await conn.execute(text(f"DROP SCHEMA {schema} CASCADE"))
        await engine.dispose()
