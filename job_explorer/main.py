"""Run the job explorer directly or once per cron invocation."""

import argparse
import asyncio
import logging
from pathlib import Path

from dotenv import load_dotenv

from models.database import dispose_engine, init_db
from services.job_explorer_agent.runner import run

ROOT = Path(__file__).resolve().parent


async def main(once=False):
    load_dotenv(ROOT / ".env")
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s | %(levelname)s | %(name)s | %(message)s",
    )
    logging.getLogger("httpx").setLevel(logging.WARNING)
    try:
        await init_db()
        await run(state_file=ROOT / ".cron-state.json" if once else None)
    finally:
        await dispose_engine()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--once", action="store_true", help="Check due sources once and exit")
    try:
        asyncio.run(main(parser.parse_args().once))
    except KeyboardInterrupt:
        logging.info("Job explorer stopped")
