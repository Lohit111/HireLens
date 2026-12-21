"""Read only the profile fields needed by the background tasks."""

import asyncio
from uuid import UUID

from models import UserRole, database
from models.user import get_user_by_id
from services.storage import resolve_candidate_resume_text


async def load_candidate(candidate_id: UUID, *, for_autofill: bool = False) -> dict | None:
    session_factory = database.async_session_factory
    if session_factory is None:
        return None

    async with session_factory() as session:
        user = await get_user_by_id(session, candidate_id, include_additional_info=for_autofill)
        if not user or user.role != UserRole.CANDIDATE:
            return None
        name, email, resume = user.name, user.email, user.resume
        extra = user.additional_info if for_autofill else None
    profile = {
        "name": name,
        "email": email,
        "resume": await asyncio.to_thread(resolve_candidate_resume_text, str(candidate_id), resume),
    }
    if extra:
        profile["additional_info"] = extra
    return profile
