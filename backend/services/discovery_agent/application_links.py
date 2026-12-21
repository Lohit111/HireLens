"""Discovery persistence tool for verified public application URLs."""

import logging

from pydantic import HttpUrl, TypeAdapter, ValidationError
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.exc import SQLAlchemyError

from models import database
from models.external_job import ExternalJob

logger = logging.getLogger(__name__)
_url = TypeAdapter(HttpUrl)


async def save_application_link(link: str) -> str:
    try:
        url = _url.validate_python(link)
    except ValidationError:
        return "invalid"
    if (url.username or url.password or not url.host or "." not in url.host
            or any(c.isspace() for c in link) or "\\" in link):
        return "invalid"
    statement = (
        insert(ExternalJob).values(link=str(url))
        .on_conflict_do_nothing(index_elements=[ExternalJob.link])
        .returning(ExternalJob.id)
    )
    try:
        async with database.async_session_factory.begin() as session:
            saved = await session.scalar(statement)
        return "saved" if saved else "duplicate"
    except SQLAlchemyError:
        logger.error("Could not persist application link")
        return "error"
