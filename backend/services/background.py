"""Single-host worker ownership and small control files shared by Uvicorn processes."""

import asyncio
import json
import logging
import os
from contextlib import asynccontextmanager
from pathlib import Path
from uuid import UUID, uuid4

from services.agent_graphs.discovery import discover
from services.candidate import load_candidate

logger = logging.getLogger(__name__)
ROOT = Path(__file__).resolve().parents[1] / "storage" / "background"


def candidate_id() -> UUID | None:
    value = os.getenv("HIRELENS_CANDIDATE_ID")
    return UUID(value) if value else None


def control_path(candidate: UUID, name: str) -> Path:
    return ROOT / f"{candidate}.{name}"


def write_control(candidate: UUID, name: str, data: dict):
    ROOT.mkdir(parents=True, exist_ok=True)
    temp = ROOT / uuid4().hex
    temp.write_text(json.dumps(data), encoding="utf-8")
    temp.replace(control_path(candidate, name))


def read_control(candidate: UUID, name: str) -> dict:
    try:
        return json.loads(control_path(candidate, name).read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}


def acquire(handle):
    # OS releases the lock even if a reload kills the process.
    if os.name == "nt":
        import msvcrt
        msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
    else:
        import fcntl
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)


async def discovery_loop(candidate):
    completed = None
    while True:
        try:
            request = read_control(candidate, "discovery").get("id", "startup")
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
        candidate = candidate_id()
    except ValueError:
        logger.error("Invalid HIRELENS_CANDIDATE_ID, expected a UUID")
        return
    if not candidate:
        logger.info("Discovery idle until HIRELENS_CANDIDATE_ID is configured")
        return
    ROOT.mkdir(parents=True, exist_ok=True)
    while True:
        with (ROOT / "workers.lock").open("a+b") as handle:
            handle.seek(0)
            try:
                acquire(handle)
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
