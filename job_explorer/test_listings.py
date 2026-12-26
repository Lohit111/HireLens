import json
import os
import unittest
from datetime import datetime, timezone
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import AsyncMock, patch

import main
from agent import listing_apis as sources, runner
from agent.agent import JobListing


class ListingTests(unittest.IsolatedAsyncioTestCase):
    async def test_fetched_jobs_file(self):
        job = JobListing("https://example.org/job?token=abc", None, "Line\ntwo", {"title": "Intern"})
        with (TemporaryDirectory() as directory,
              patch.object(main, "ROOT", Path(directory)),
              patch.object(main, "init_db"), patch.object(main, "dispose_engine"),
              patch.object(main, "run", side_effect=lambda **kw: runner.log_fetched_jobs("Demo", [job]))):
            await main.main(once=True)
            line = (Path(directory) / "logs/jobs.log").read_text(encoding="utf-8")
            self.assertEqual(len(line.splitlines()), 1)
            row = json.loads(line)
            self.assertEqual(row["source"], "Demo")
            self.assertEqual(row["title"], "Intern")
            self.assertEqual(row["link"], "https://example.org/job")

    async def test_gemini_source_extracts_once_inside_run(self):
        api = sources.LeverAPI()
        url = "https://example.org/apply"
        row = {"text": "Software Engineer", "location": "India", "applyUrl": url}
        api.jobs = AsyncMock(return_value=[row])
        with (patch.dict(os.environ, {"LEVER_BOARDS": "demo", "LEVER_INTERVAL_SECONDS": "60"}),
              patch("agent.listing_apis.asyncio.sleep", new_callable=AsyncMock),
              patch("agent.agent.get_gemini_chat_model") as model):
            invoke = AsyncMock(return_value={"jobs": [{
                "record_index": 0, "link": url, "posted_on": None,
                "description": " Developer ", "other_blob": [],
            }]})
            model.return_value.with_structured_output.return_value.ainvoke = invoke
            self.assertEqual(await api.run(), [JobListing(url, None, "Developer", {})])
            self.assertIsNone(await api.run())
            invoke.assert_awaited_once()

    async def test_tracker_to_worker(self):
        api = sources.GitHubInternshipTracker()
        job = {"url": "https://example.org/intern", "status": "open",
               "date_posted": "2026-12-01", "title": "Intern", "source": "custom"}
        data = [job, dict(job, status="closed"), dict(job, url=""),
                dict(job, url="https://example.org/other", date_posted="unknown",
                     description="Details")]
        with (TemporaryDirectory() as directory,
              patch.dict(os.environ, {"GITHUB_INTERNSHIP_ENABLED": "true",
                                      "GITHUB_INTERNSHIP_INTERVAL_SECONDS": "60"}),
              patch.object(sources, "fetch", return_value=data) as fetch,
              patch.object(sources, "extract_listings") as extract,
              patch.object(runner, "job_listing_apis", [api]),
              patch.object(runner, "save_db", return_value=2) as save):
            state = Path(directory) / "state.json"
            await runner.run(state)
            await runner.run(state)
            fetch.assert_awaited_once()
            extract.assert_not_awaited()
            save.assert_awaited_once()
            rows, source = save.await_args.args
            self.assertEqual(source, "GitHubInternshipTracker")
            self.assertEqual(len(rows), 2)
            self.assertEqual(rows[0].posted_on, datetime(2026, 12, 1, tzinfo=timezone.utc))
            self.assertEqual(rows[0].description, "Intern")
            self.assertEqual(rows[0].other_blob["original_source"], "custom")
            self.assertIsNone(rows[1].posted_on)
            self.assertEqual(rows[1].description, "Details")
