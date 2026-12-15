"""Single-host background job discovery."""

import asyncio
import logging
import os
from contextlib import asynccontextmanager

from services import worker_control as control
from services.candidate import load_candidate
from .discovery import discover

logger = logging.getLogger(__name__)


async def discovery_loop(candidate):
    completed = None
    if os.getenv("HIRELENS_DISCOVERY_ON_STARTUP", "false").strip().lower() != "true":
        # The control file survives restarts. Only process new requests.
        completed = control.read_control(candidate, "discovery").get("id", "startup")
        logger.info("Automatic discovery disabled. Waiting for a manual request.")
    while True:
        try:
            request = control.read_control(candidate, "discovery").get("id", "startup")
            if completed != request:
                profile = await load_candidate(candidate)
                if profile and profile["resume"]:
                    completed = request
                    async with asyncio.timeout(180):
                        await discover(profile["resume"])
                    logger.info("Discovery completed")
        except Exception as exc:
            logger.warning("Discovery worker failed (%s)", type(exc).__name__)
        await asyncio.sleep(5)


async def supervise():
    try:
        candidate = control.candidate_id()
    except ValueError:
        logger.error("Invalid HIRELENS_CANDIDATE_ID, expected a UUID")
        return
    if not candidate:
        logger.info("Discovery idle until HIRELENS_CANDIDATE_ID is configured")
        return
    control.ROOT.mkdir(parents=True, exist_ok=True)
    while True:
        with (control.ROOT / "workers.lock").open("a+b") as handle:
            handle.seek(0)
            try:
                control.acquire(handle)
            except OSError:
                await asyncio.sleep(2)
                continue
            await discovery_loop(candidate)


async def run_workers():
    while True:
        try:
            await supervise()
            return
        except Exception as exc:
            logger.error("Background setup failed (%s)", type(exc).__name__)
            await asyncio.sleep(10)


@asynccontextmanager
async def background_workers():
    task = asyncio.create_task(run_workers(), name="discovery")
    try:
        yield
    finally:
        task.cancel()
        await asyncio.gather(task, return_exceptions=True)
