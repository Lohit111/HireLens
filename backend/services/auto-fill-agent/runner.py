"""Manual autofill sessions and automatic starts on Chrome foreground transitions."""

import asyncio
import logging
import os
from contextlib import asynccontextmanager
from uuid import uuid4

from services import worker_control as control
from . import adb, autofill

logger = logging.getLogger(__name__)
CHROME = "com.android.chrome"


class Runner:
    def __init__(self):
        self.task = None

    def start(self, candidate, serial, package, allow_submit, max_steps):
        control.ROOT.mkdir(parents=True, exist_ok=True)
        handle = (control.ROOT / "autofill.lock").open("a+b")
        try:
            control.acquire(handle)
        except OSError:
            handle.close()
            raise adb.Stop("already_running")
        try:
            state = {"id": uuid4().hex, "status": "running", "step": 0}
            control.write_control(candidate, "autofill", state)
            self.task = asyncio.create_task(
                self.execute(handle, state, candidate, serial, package, allow_submit, max_steps),
                name="autofill",
            )
            return state.copy()
        except BaseException:
            handle.close()
            raise

    async def execute(self, handle, state, candidate, serial, package, allow_submit, max_steps):
        def check():
            if control.read_control(candidate, "stop").get("id") == state["id"]:
                raise adb.Stop("cancelled")

        def progress(step, action):
            state.update(step=step, action=action)
            control.write_control(candidate, "autofill", state)

        with handle:
            logger.info("Autofill started run=%s package=%s max_steps=%d allow_submit=%s",
                        state["id"], package, max_steps, allow_submit)
            try:
                async with asyncio.timeout(600):
                    reason = await autofill.run(candidate, serial, package, allow_submit,
                                                max_steps, check, progress)
            except adb.Stop as exc:
                reason = str(exc)
            except asyncio.CancelledError:
                reason = "cancelled"
            except TimeoutError:
                reason = "timeout"
            except Exception as exc:
                logger.warning("Autofill failed (%s)", type(exc).__name__)
                reason = "failed"
            state.update(status=reason)
            logger.info("Autofill ended (%s) run=%s", reason, state["id"])
            control.write_control(candidate, "autofill", state)


async def poll_chrome(runner, candidate):
    serial = previous = automatic = None
    logger.info("Watching Android foreground app for switches to Chrome")
    while True:
        await asyncio.sleep(1)
        try:
            devices = await adb.devices()
            current = devices[0] if len(devices) == 1 else None
            if current != serial:
                if automatic and not automatic.done():
                    automatic.cancel()
                serial, previous = current, None
            if not serial:
                continue
            package = await adb.foreground_package(serial)
            if package is None or package == previous:
                continue
            prior, previous = previous, package
            if package != CHROME:
                if automatic and not automatic.done():
                    logger.info("Left Chrome, stopping automatic autofill")
                    automatic.cancel()
            elif prior is not None:
                logger.info("Switched to Chrome, starting autofill")
                runner.start(candidate, serial, CHROME, allow_submit=False, max_steps=100)
                automatic = runner.task
        except adb.Stop as exc:
            logger.info("Skipped automatic autofill (%s)", exc)
        except Exception as exc:
            logger.warning("Chrome polling failed (%s), retrying", type(exc).__name__)
            await asyncio.sleep(4)


async def watch_chrome(runner):
    if os.getenv("HIRELENS_AUTO_CHROME", "true").lower() != "true":
        return
    try:
        candidate = control.candidate_id()
    except ValueError:
        return
    if not candidate:
        return
    control.ROOT.mkdir(parents=True, exist_ok=True)
    while True:
        with (control.ROOT / "chrome-monitor.lock").open("a+b") as handle:
            try:
                control.acquire(handle)
            except OSError:
                await asyncio.sleep(2)
                continue
            await poll_chrome(runner, candidate)


@asynccontextmanager
async def autofill_runtime(app):
    runner = Runner()
    app.state.autofill = runner
    monitor = asyncio.create_task(watch_chrome(runner), name="chrome-monitor")
    try:
        yield
    finally:
        monitor.cancel()
        await asyncio.gather(monitor, return_exceptions=True)
        if runner.task:
            runner.task.cancel()
            await asyncio.gather(runner.task, return_exceptions=True)
