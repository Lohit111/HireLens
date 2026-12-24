"""Read the selected candidate from the existing HireLens database."""

import asyncio
import logging
import os
from pathlib import Path
from uuid import UUID

from pypdf import PdfReader
from sqlalchemy import text
from sqlalchemy.ext.asyncio import create_async_engine

ROOT = Path(__file__).resolve().parents[1]


def resume_text(candidate_id: UUID, value: str | None) -> str:
    value = (value or "").strip()
    if not (value.startswith("resumes/") or value.lower().endswith(".pdf")):
        return value
    directory = ROOT / os.getenv("RESUME_DIR", "../backend/storage/resumes")
    try:
        with (directory / str(candidate_id) / "resume.pdf").open("rb") as stream:
            pages = (page.extract_text() or "" for page in PdfReader(stream).pages)
            return "\n".join(page.strip() for page in pages if page.strip())[:12000]
    except Exception as exc:
        logging.warning("Could not read candidate PDF (%s)", type(exc).__name__)
        return ""


async def load_candidate(candidate_id: UUID) -> dict | None:
    engine = create_async_engine(os.environ["DATABASE_URL"], connect_args={"timeout": 10})
    try:
        async with engine.connect() as conn:
            result = await conn.execute(text(
                "SELECT name, email, resume, additional_info FROM users "
                "WHERE id = :candidate AND role = 'candidate'"
            ), {"candidate": candidate_id})
            row = result.mappings().one_or_none()
    finally:
        await engine.dispose()
    if row is None:
        return None
    profile = dict(row)
    profile["resume"] = await asyncio.to_thread(resume_text, candidate_id, profile["resume"])
    if not profile["additional_info"]:
        del profile["additional_info"]
    return profile
