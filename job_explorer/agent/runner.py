"""Collect external jobs sequentially and persist each successful source."""

import asyncio
import json
import logging
from pathlib import Path
from time import monotonic, time
from datetime import datetime, timezone

from pydantic import HttpUrl
from sqlalchemy import case, func
from sqlalchemy.dialects.postgresql import insert

from models import database, ExternalJob
from agent.agent import JobListing
from agent.listing_apis import job_listing_apis

log = logging.getLogger(__name__)
jobs_log = logging.getLogger("job_explorer.jobs")
INTERVAL_SECONDS = 180


def log_fetched_jobs(source: str, listings: list[JobListing]):
    fetched_at = datetime.now(timezone.utc).isoformat()
    for job in listings:
        fields = {key.lower().replace(" ", "_"): value for key, value in job.other_blob.items()}
        jobs_log.info(json.dumps({
            "fetched_at": fetched_at,
            "source": source,
            "title": fields.get("title") or fields.get("job_title"),
            "company": fields.get("company") or fields.get("company_name"),
            "location": fields.get("location") or fields.get("locations"),
            "posted_on": job.posted_on,
            "description": job.description,
            "link": job.link.split("?")[0].split("#")[0],
        }, ensure_ascii=False, default=str))


async def save_db(listings: list[JobListing], source: str) -> int:
    rows = {}
    duplicates = 0
    for link, posted_on, description, other_blob in listings:
        try:
            url = HttpUrl(link)
            if (url.username or url.password or not url.host or "." not in url.host
                    or any(c.isspace() for c in link) or "\\" in link):
                continue
        except (TypeError, ValueError):
            continue
        duplicates += int(str(url) in rows)
        rows[str(url)] = {
            "link": str(url),
            "description": description,
            "posted_on": posted_on,
            "other_blob": {**other_blob, "source": source},
        }
    log.info("%s database upsert unique=%d invalid=%d duplicates=%d",
             source, len(rows), len(listings) - len(rows) - duplicates, duplicates)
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

    log.info("%s transaction starting rows=%d missing_dates=%d", source, len(rows), len(undated))
    async with database.async_session_factory.begin() as session:
        await session.execute(stmt.on_conflict_do_update(
            index_elements=[ExternalJob.link], set_=updates,
        ))
    log.info("%s transaction committed rows=%d", source, len(rows))
    return len(rows)


async def run(state_file: Path | None = None):
    # Cron launches a new process each time. Keep the rotation and next due
    # times across invocations, translating wall time to the adapters' clocks.
    if state_file and state_file.exists():
        state = json.loads(state_file.read_text(encoding="utf-8"))
        for api in job_listing_apis:
            saved = state.get(type(api).__name__, {})
            api.query_index = saved.get("query_index", 0)
            api.next_run = monotonic() + max(0, saved.get("next_run", 0) - time())

    log.info("Job explorer started with %d sources", len(job_listing_apis))

    cycle = 0
    while True:
        cycle += 1
        cycle_start = monotonic()
        total = failures = skipped = 0
        log.info("Cycle %d started", cycle)
        for position, api in enumerate(job_listing_apis, 1):
            source = type(api).__name__
            started = monotonic()
            stage = "run"
            log.info("Cycle %d source %d/%d %s checking eligibility",
                     cycle, position, len(job_listing_apis), source)

            try:
                listings = await api.run()

                if listings is None:
                    skipped += 1
                    log.info("%s skipped", source)
                    continue

                if not listings:
                    log.info("%s returned no listings", source)
                    continue

                log_fetched_jobs(source, listings)
                stage = "database upsert"
                saved = await save_db(listings, source)
                total += saved

                log.info(
                    "%s saved %d listings in %.2fs",
                    source, saved, monotonic() - started
                )

            except Exception as exc:
                failures += 1
                log.warning(
                    "%s %s failed after %.2fs (%s)",
                    source, stage, monotonic() - started,
                    type(exc).__name__
                )

        log.info("Cycle %d finished upserts=%d skipped=%d source_exceptions=%d elapsed=%.2fs",
                 cycle, total, skipped, failures, monotonic() - cycle_start)
        if state_file:
            state = {
                type(api).__name__: {
                    "query_index": api.query_index,
                    "next_run": time() + max(0, api.next_run - monotonic()),
                }
                for api in job_listing_apis
            }
            temp = state_file.with_suffix(".tmp")
            temp.write_text(json.dumps(state), encoding="utf-8")
            temp.replace(state_file)
            return
        log.info("Sleeping %ds before next check", INTERVAL_SECONDS)
        await asyncio.sleep(INTERVAL_SECONDS)
