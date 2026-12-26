# Job Explorer

Run from this directory with Python 3.12 and PostgreSQL. The explorer has its
own configuration and creates only the external_jobs table if missing.
Point DATABASE_URL at the same database as the backend to share listings.
For existing tables, start the backend once before importing to apply the
UUID migration. Updating a listing by link preserves its application-facing ID.

```powershell
uv venv --python 3.12
uv pip install -r requirements.txt
Copy-Item .env.example .env -NoClobber
```

## Run

For cron or Windows Task Scheduler, run one pass every three minutes.
Use absolute paths to the virtual environment's Python and main.py if the
scheduler runs outside this directory. Prevent overlapping invocations.

```powershell
.\.venv\Scripts\python.exe main.py --once
```

Example Linux crontab entry for an installation in /opt/job_explorer

```cron
*/3 * * * * cd /opt/job_explorer && flock -n .venv/explorer.lock .venv/bin/python main.py --once
```

Each invocation checks due sources and exits. The worker saves cooldowns
and query positions in .cron-state.json beside main.py. The first invocation
checks all enabled sources. The scheduler needs write access to this directory.

For continuous operation without an external scheduler, run a single process

```powershell
.\.venv\Scripts\python.exe main.py
```

This mode checks sources immediately, then waits 180 seconds after each cycle.
It keeps cooldowns and query positions in memory. Use only one mode at a time.
Each source starts its cooldown before fetching, even if the request fails.
INFO logs show query and board progress, filtering, Gemini validation and upserts.
Each run appends one JSON line per structured listing to `logs/jobs.log`
before database deduplication and upsert. Entries include the fetch time,
source, title, company, location, posting date, description and URL without
query parameters or fragments. The log rotates at 5 MiB with three backups.

## Configure sources

The [GitHub internship tracker](https://github.com/Sarthzk/internship-tracker)
imports open listings with URLs directly every two hours. Set
`GITHUB_INTERNSHIP_ENABLED=false` to disable it or change
`GITHUB_INTERNSHIP_INTERVAL_SECONDS`. Missing descriptions use the title,
company and locations. The feed's source is saved as `original_source`.

Set `GOOGLE_API_KEY` or `GEMINI_API_KEY` in `job_explorer/.env` for extraction
from the other sources. The shared model uses `GEMINI_MODEL`. The separate
`GEMINI_SEARCH_ENABLED` switch only controls Google Search as a listing source.
Each nonempty Gemini-based source sends its full list of records in one extraction
request, including records seen on previous cycles. These calls can consume
paid credits. If the input or response exceeds model limits, extraction can
fail for the entire source.

Set source options using [.env.example](.env.example). Board lists
are comma-separated slugs. An empty list disables the board source.

| Source | Configuration |
|---|---|
| [Lever](https://github.com/lever/postings-api) | `LEVER_BOARDS` defaults to `palantir,spotify` |
| [Greenhouse](https://docs.greenhouse.io/job-board) | `GREENHOUSE_BOARDS` |
| [Ashby](https://developers.ashbyhq.com/docs/public-job-posting-api) | `ASHBY_BOARDS` |

The remaining sources rotate comma-separated `JOB_SEARCH_ROLES` and
`JOB_SEARCH_LOCATIONS`. Omit both for built-in defaults. Including India
alongside cities alternates city and nationwide queries. Each source has its
own query position and per-run limit.

| Source | Additional settings |
|---|---|
| [JobSpy](https://github.com/speedyapply/JobSpy) | Install optional `python-jobspy` and set `JOBSPY_ENABLED=true` |
| [JSearch](https://www.openwebninja.com/api/jsearch/docs) | `JSEARCH_API_KEY` for OpenWeb Ninja |
| [Tavily](https://docs.tavily.com/documentation/api-reference/endpoint/search) | `TAVILY_API_KEY` |
| [Gemini](https://ai.google.dev/gemini-api/docs/google-search) | `GEMINI_SEARCH_ENABLED=true` and `GOOGLE_API_KEY` or `GEMINI_API_KEY` |

Tavily and Gemini search for individual postings using web results.
Descriptions from search may be snippets.

## Storage and extension

New imports update existing descriptions and metadata by link. A missing date
uses the database default on insert and preserves the existing date on update.
Jobs absent from later results remain in the table.

Register new sources in [job_listing_apis](agent/listing_apis.py).
For raw data, subclass `GeminiListingAPI` and implement `fetch_records()`.
Its shared `run()` handles extraction. For structured feeds, subclass
`ListingAPI` and implement `run()` directly. Both return a list of
`JobListing(link, posted_on, description, other_blob)`, an empty list when
there are no matches, or `None` when skipped. Keep credentials out of
the records. The [extraction agent](agent/agent.py)
asks Gemini to identify the application link, date, description and string
metadata. It rejects links absent from the corresponding input and leaves
uncertain dates to the database default. Failed requests are logged and skipped.
Each source's validated results are deduplicated by URL and saved in one upsert.
Review extraction quality when a provider changes its response format.
