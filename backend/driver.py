import asyncio
import logging

from dotenv import load_dotenv

load_dotenv()

from services.job_explorer_agent.runner import run

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(name)s | %(message)s",
)


if __name__ == "__main__":
    try:
        asyncio.run(run())
    except KeyboardInterrupt:
        logging.info("Job explorer stopped")
