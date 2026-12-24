"""Run the local Android autofill worker."""

import argparse
import asyncio
import json
import logging
import os
from pathlib import Path
from subprocess import SubprocessError

from dotenv import load_dotenv

from services import worker_control as control


async def run(args, candidate):
    from services.auto_fill_agent import adb
    from services.auto_fill_agent.runner import Runner, watch_chrome

    runner = Runner()
    try:
        if args.once:
            devices = await adb.devices()
            serial = args.serial or (devices[0] if len(devices) == 1 else None)
            if serial not in devices:
                raise SystemExit("Connect one authorized device or specify --serial.")
            runner.start(candidate, serial, args.package, args.allow_submit, args.max_steps)
            await runner.task
        else:
            await watch_chrome(runner, candidate)
    except adb.Stop as exc:
        raise SystemExit(str(exc)) from None
    except (OSError, SubprocessError) as exc:
        raise SystemExit(f"Check ADB and local file access ({type(exc).__name__}).") from None
    finally:
        if runner.task and not runner.task.done():
            runner.task.cancel()
            await asyncio.gather(runner.task, return_exceptions=True)


def main():
    load_dotenv(Path(__file__).with_name(".env"))
    logging.basicConfig(level=logging.INFO, format="%(asctime)s | %(levelname)s | %(message)s")
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--once", action="store_true", help="Fill the current form once")
    mode.add_argument("--status", action="store_true", help="Show the last run")
    mode.add_argument("--stop", action="store_true", help="Cancel the active form")
    parser.add_argument("--serial", help="Authorized Android device for --once")
    parser.add_argument("--package", help="Foreground package for --once (default Chrome)")
    parser.add_argument("--max-steps", type=int, help="Manual step limit (1-60, default 25)")
    parser.add_argument("--allow-submit", action="store_true", help="Allow submission for --once")
    args = parser.parse_args()
    if not args.once and (args.serial or args.package or args.max_steps is not None or args.allow_submit):
        parser.error("Device, package, step and submission options require --once")
    if args.max_steps is not None and not 1 <= args.max_steps <= 60:
        parser.error("--max-steps must be between 1 and 60")
    args.max_steps = args.max_steps or 25
    args.package = args.package or "com.android.chrome"
    try:
        candidate = control.candidate_id()
    except ValueError:
        parser.error("Invalid HIRELENS_CANDIDATE_ID")
    if not candidate:
        parser.error("Set HIRELENS_CANDIDATE_ID in auto_fill/.env")

    if args.status or args.stop:
        state = control.read_control(candidate, "autofill") or {"status": "idle"}
        if args.stop and state["status"] == "running":
            control.write_control(candidate, "stop", {"id": state["id"]})
            state["status"] = "stopping"
        print(json.dumps(state))
        return

    if not args.once and os.getenv("HIRELENS_AUTO_CHROME", "true").strip().lower() != "true":
        parser.error("Chrome monitoring disabled. Use --once to run manually.")
    if not os.getenv("DATABASE_URL") or not (os.getenv("GOOGLE_API_KEY") or os.getenv("GEMINI_API_KEY")):
        parser.error("Configure DATABASE_URL and a Gemini API key in auto_fill/.env")
    try:
        asyncio.run(run(args, candidate))
    except KeyboardInterrupt:
        logging.info("Autofill stopped")


if __name__ == "__main__":
    main()
