"""Read only the profile fields needed by the background tasks."""

import asyncio
from uuid import UUID

from models import UserRole, database
from models.user import get_user_by_id
from services.storage import resolve_candidate_resume_text


async def load_candidate(candidate_id: UUID) -> dict | None:
    async with database.async_session_factory() as session:
        user = await get_user_by_id(session, candidate_id)
        if not user or user.role != UserRole.CANDIDATE:
            return None
        name, email, resume = user.name, user.email, user.resume
    return {
        "name": name,
        "email": email,
        "resume": await asyncio.to_thread(resolve_candidate_resume_text, str(candidate_id), resume),
    }
