"""Collect external jobs sequentially and persist each successful source."""

import asyncio
import logging
import os
from contextlib import asynccontextmanager
from time import monotonic

from pydantic import HttpUrl
from sqlalchemy import case, func
from sqlalchemy.dialects.postgresql import insert

from models import database, ExternalJob
from .agent import extract_listings
from .listing_apis import job_listing_apis

log = logging.getLogger(__name__)
INTERVAL_SECONDS = 180
# INTERVAL_SECONDS = 20
_task: asyncio.Task | None = None


async def save_db(listings, source):
    rows = {}
    for link, posted_on, description, other_blob in listings:
        try:
            url = HttpUrl(link)
            if (url.username or url.password or not url.host or "." not in url.host
                    or any(c.isspace() for c in link) or "\\" in link):
                continue
        except (TypeError, ValueError):
            continue
        rows[str(url)] = {
            "link": str(url),
            "description": description,
            "posted_on": posted_on,
            "other_blob": {**other_blob, "source": source},
        }
    log.info("%s database upsert: %d unique links, %d invalid or duplicate listings skipped",
             source, len(rows), len(listings) - len(rows))
    if not rows:
        return 0

    # New undated jobs use the import time. On conflict keep their original date.
    undated = []
    for row in rows.values():
        if row["posted_on"] is None:
            undated.append(row["link"])
            row["posted_on"] = func.now()

    stmt = insert(ExternalJob).values(list(rows.values()))
    updates = {
        "description": stmt.excluded.description,
        "other_blob": stmt.excluded.other_blob,
    }
    if len(undated) < len(rows):
        updates["posted_on"] = case(
            (ExternalJob.link.in_(undated), ExternalJob.posted_on),
            else_=stmt.excluded.posted_on,
        ) if undated else stmt.excluded.posted_on

    async with database.async_session_factory.begin() as session:
        await session.execute(stmt.on_conflict_do_update(
            index_elements=[ExternalJob.link], set_=updates,
        ))
    return len(rows)


async def run():
    log.info("Job explorer started with %d sources", len(job_listing_apis))

    while True:
        for api in job_listing_apis:
            source = type(api).__name__
            started = monotonic()
            stage = "fetch"

            try:
                records = await api.run()

                if records is None:
                    continue

                if not records:
                    log.info("%s returned no records", source)
                    continue

                stage = "Gemini extraction"

                log.info("%s fetched %d records", source, len(records))

                listings = await extract_listings(records)

                if not listings:
                    continue

                stage = "database upsert"
                saved = await save_db(listings, source)

                log.info(
                    "%s saved %d listings in %.2fs",
                    source, saved, monotonic() - started
                )

            except Exception as exc:
                log.warning(
                    "%s %s failed after %.2fs (%s)",
                    source, stage, monotonic() - started,
                    type(exc).__name__
                )

        await asyncio.sleep(INTERVAL_SECONDS)


def start():
    global _task
    if _task is None or _task.done():
        _task = asyncio.create_task(run(), name="job-explorer")
    else:
        log.info("Job explorer already running")
    return _task


@asynccontextmanager
async def background_workers():
    global _task
    if os.getenv("HIRELENS_DISCOVERY_ON_STARTUP", "true").strip().lower() == "true":
        start()
    else:
        log.info("Job explorer automatic startup disabled")
    try:
        yield
    finally:
        if _task:
            _task.cancel()
            await asyncio.gather(_task, return_exceptions=True)
            _task = None
            log.info("Job explorer stopped")
