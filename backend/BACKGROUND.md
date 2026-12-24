# External job imports

The [runner](services/job_explorer_agent/runner.py) starts with the backend and
cycles through [configured sources](services/job_explorer_agent/listing_apis.py)
in order. It waits three minutes before each adapter, including the first
and disabled adapters. After the last source it repeats the cycle.
Disabled adapters return None. Empty or disabled sources do not call Gemini.

## Run

Set `HIRELENS_DISCOVERY_ON_STARTUP=false` to start the loop manually instead.
With the backend running, use PowerShell.

```powershell
Invoke-RestMethod -Method Post http://localhost:8000/api/background/discovery
```

The endpoint returns 202. Repeated calls reuse the existing loop without
resetting its timer. Each backend process owns one loop and cancels it at shutdown.
Use one server process to avoid duplicate imports across workers.

`GET /api/background/external-jobs` returns URL strings newest first for Flutter
Explore. Refreshing the list reads the database without starting another import.

## Configure sources

Set `GOOGLE_API_KEY` or `GEMINI_API_KEY` in `backend/.env` for extraction
from **all** sources. The shared model uses `GEMINI_MODEL`. The separate
`GEMINI_SEARCH_ENABLED` switch only controls Google Search as a listing source.
Each nonempty source sends its full list of records in one Gemini extraction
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

The remaining sources require a nonempty `JOB_SEARCH_QUERY` such as
`Python developer India` and the settings below. Unconfigured sources are skipped.

| Source | Additional settings |
|---|---|
| [JobSpy](https://github.com/speedyapply/JobSpy) | Install optional `python-jobspy` and set `JOBSPY_ENABLED=true` |
| [JSearch](https://www.openwebninja.com/api/jsearch/docs) | `JSEARCH_API_KEY` for OpenWeb Ninja |
| [Adzuna](https://developer.adzuna.com/overview) | `ADZUNA_APP_ID`, `ADZUNA_APP_KEY`, country code `ADZUNA_COUNTRY` (default in), `ADZUNA_PAGES` (default 1) |
| [SerpApi](https://serpapi.com/google-jobs-api) | `SERPAPI_API_KEY` |
| [Tavily](https://docs.tavily.com/documentation/api-reference/endpoint/search) | `TAVILY_API_KEY` |
| [Brave](https://api-dashboard.search.brave.com/documentation/services/web-search) | `BRAVE_SEARCH_API_KEY` |
| [Gemini](https://ai.google.dev/gemini-api/docs/google-search) | `GEMINI_SEARCH_ENABLED=true` and `GOOGLE_API_KEY` or `GEMINI_API_KEY` |

Tavily, Brave and Gemini search for Lever, Greenhouse and Ashby postings.
Descriptions from search may be snippets.

## Storage and extension

On first startup against the old UUID/link table, [init_db](models/database.py)
keeps the links, drops the old UUID column and makes link the primary key.
Back up UUIDs before upgrading if an external system uses them. Old rows receive
an empty description, the migration timestamp and empty metadata.
New imports update existing descriptions and metadata by link. A missing date
uses the database default on insert and preserves the existing date on update.
Jobs absent from later results remain in the table.

To add a source, implement an async `run()` returning a list of raw records
and append an instance to `job_listing_apis`. Keep request credentials out of
the records. The [extraction agent](services/job_explorer_agent/agent.py)
asks Gemini to identify the application link, date, description and string
metadata. It rejects links absent from the corresponding input and leaves
uncertain dates to the database default. Failed requests are logged and skipped.
Each source's validated results are deduplicated by URL and saved in one upsert.
Review extraction quality when a provider changes its response format.

Run `python -m pytest tests/test_job_explorer.py` from the backend directory
to test the adapters with local fixtures.
