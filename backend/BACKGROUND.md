# HireLens job discovery agent

HireLens uses one configured candidate's résumé to find relevant application
links. The backend saves each distinct URL in PostgreSQL. Flutter reads the
saved links in the **External** tab. The **Jobs** tab continues to show
in-app jobs.

**The list is shared.** The configured candidate determines what the agent
searches for. Every candidate sees the same saved links, including links
from earlier runs. Changing the configured candidate leaves existing rows
in place.

## How a run works

```mermaid
flowchart TD
    A[Manual request or optional startup search] --> B[Load candidate and résumé]
    B -->|Missing or empty| C[Wait five seconds]
    C --> B
    B -->|Readable| D[Gemini suggests up to three job titles]
    D --> E[Search public Lever postings]
    E --> F[Check direct application URLs against Lever]
    F -->|Verified postings| G[Gemini selects relevant posting indices]
    G --> H[Save each selected URL]
    H --> I[(external_jobs)]
    I --> J[GET /api/background/external-jobs]
    J --> K[ExternalJobsProvider]
    K --> L[Flutter External tab]
```

The agent follows a fixed sequence. Gemini makes two decisions. Python
controls which sites to contact, how many postings to fetch and which
URLs can be written to the database.

### 1. Start the worker and load the résumé

[FastAPI startup](main.py) initializes the database and schedules the
[discovery worker](services/discovery-agent/background.py) as an asynchronous task.
The server can handle requests while discovery runs. A file lock allows
one worker at a time among processes sharing the same backend directory.
Shutdown cancels the task before disposing of the database engine.

The [candidate loader](services/candidate.py) checks that the configured
user exists and has the candidate role. It resolves stored PDF or inline
text through the [existing storage service](services/storage.py) in a
background thread. Discovery receives only the résumé text. Any personal
details in that text are included in the Gemini request.

### 2. Turn the résumé into search terms

The [discovery agent](services/discovery-agent/discovery.py) uses the
[shared Gemini factory](services/agent_graphs/llm.py) at temperature zero.
The first call considers skills, qualifications and experience. It returns
short job titles in a structured response. For example, a résumé describing
Python, FastAPI and PostgreSQL work might produce the following search plan.

```json
{"roles": ["Python Developer", "Backend Engineer"]}
```

The agent keeps up to three titles, each limited to 70 characters.
If there are no usable titles, the run ends without a search.

### 3. Find and verify postings

The [search tools](services/discovery-agent/job_search.py) currently support **Lever-hosted
jobs only**. They use two ways to find postings.

| Source | Selection rule |
| --- | --- |
| Configured Lever boards | Request up to 100 jobs per board from up to five boards. Rank titles by the number of distinct words shared with the suggested roles. Skip titles with no overlap. |
| Optional Brave Search | Search for the first two suggested roles using `site:jobs.lever.co`. Request six results per role and keep only recognized Lever posting URLs. |

When Brave is enabled, its results come first, followed by ranked board
results. The agent checks up to 16 distinct posting URLs. For each one it
requests the public posting from Lever and checks that the returned
`applyUrl` matches the expected employer and posting ID. This verifies the
URL against the listing. The agent never opens or submits the form.

### 4. Choose relevant openings

If any postings pass verification, a second Gemini call receives the
résumé and up to 4,500 characters of text per opening. The prompt asks
Gemini to compare skills, qualifications and seniority and exclude
uncertain matches.

For example, given three verified postings, the response
`{"indices": [0, 2]}` selects the first and third. Python looks up the
corresponding verified URLs and ignores indices outside the list. Gemini
does not generate the URLs. The descriptions are used only during the run.

### 5. Save links and display them

The agent calls [save_application_link(link)](services/discovery-agent/application_links.py)
for each selected URL. This tool validates the URL, opens a database
transaction and inserts the link. PostgreSQL's unique constraint and
`ON CONFLICT DO NOTHING` prevent duplicates even during concurrent inserts.
The [external_jobs model](models/external_job.py) has just two columns.

| Column | Type | Constraint |
| --- | --- | --- |
| `id` | UUID | Primary key |
| `link` | String | Unique and required |

The tool returns `saved`, `duplicate`, `invalid` or `error`. The discovery
agent has no SQL queries or database sessions. Saved links remain until
removed separately. Later searches do not expire closed postings.

The [read endpoint](api/background.py) returns a sorted JSON array of
URL strings. [ExternalJobsProvider](../frontend/lib/providers/external_jobs_provider.dart)
fetches that array when the candidate opens the
[External tab](../frontend/lib/screens/candidate/external_jobs.dart) or taps
refresh. Refresh reads the database only. Tapping a link opens it in the
device's default browser or associated app. [Autofill](AUTOFILL.md) starts
only through a separate endpoint.

## Run the demo

Run from the backend directory with Python 3.11+ and the existing PostgreSQL
and Gemini settings. Install `requirements.txt` in the backend environment.
The worker uses HTTPX, the shared Gemini factory, the existing user record
and the same PDF or inline resume resolver as the interview agents.

### Configure the demo

1. Register a candidate in HireLens. Put the candidate UUID in
   `HIRELENS_CANDIDATE_ID` in `.env`. Leave it blank to keep discovery idle.
   Only configure a candidate who has agreed to discovery and Gemini processing.
2. Keep the demo on localhost. The discovery trigger is unauthenticated.
3. Set `DATABASE_URL`, `GOOGLE_API_KEY` (or `GEMINI_API_KEY`) and optionally
   `GEMINI_MODEL` as for the other agents. Start the usual FastAPI server
   with `python -m uvicorn main:app --host 127.0.0.1 --port 8000`.
   Restart after changing configuration. No additional worker command is needed.

### When discovery runs

Startup creates only `external_jobs(id UUID PRIMARY KEY, link VARCHAR UNIQUE NOT NULL)`
for this feature. Discovery is manual by default. Restarts and reloads ignore
previous requests. Set `HIRELENS_DISCOVERY_ON_STARTUP=true` in `.env` to
enable one automatic search per worker startup. After a search is requested,
the worker checks every five seconds for a readable resume. Concurrent
requests can be coalesced. After replacing a resume or a failed search, request
another run. Check the server logs and query `SELECT link FROM external_jobs`.
Links are global and unique across all runs.

Set `LEVER_BOARDS` to comma-separated employer slugs from jobs.lever.co
(default `palantir,spotify`, up to five boards and 100 postings per board).
Optional `BRAVE_SEARCH_API_KEY` enables [Brave web search](https://api-dashboard.search.brave.com/)
for additional Lever employers using Gemini-generated role titles.
The search tools use [Lever's public API](https://github.com/lever/postings-api).

### Check results or request another run

Run these commands in a second PowerShell terminal while FastAPI is running.

```powershell
$base = 'http://127.0.0.1:8000/api/background'

# Read saved links without starting a search
Invoke-RestMethod -Method Get -Uri "$base/external-jobs"

# Request another discovery run for the configured candidate
Invoke-RestMethod -Method Post -Uri "$base/discovery"
```

The POST returns HTTP 202 with `{"queued": true}`. The worker picks up
the request on its next check. Wait for the completion log and refresh
the External tab to see any new links.

### Read the server logs

| Terminal message | Meaning |
| --- | --- |
| `Discovery idle until HIRELENS_CANDIDATE_ID is configured` | Set the candidate UUID in `.env` and restart the backend. |
| `Public board unavailable for ...` | That employer's board could not be read. Other sources can still return results. |
| `No verified openings for this search` | No posting passed the search and URL checks. The second Gemini call was skipped. |
| `Application link result saved` | One new URL was committed. |
| `Application link result duplicate` | The URL was already present. |
| `Application link result invalid` or `error` | URL validation failed or the database operation failed. |
| `Discovery completed` | The run finished. It may have added zero links. |
| `Discovery worker failed (...)` | Check the exception type. The discovery call has a 180-second timeout. Request another run after fixing the cause. |

If there is no discovery output, check that the configured UUID belongs to
a candidate with readable résumé text. The worker waits silently while
the record or résumé is missing. The five-second check does not repeatedly
call Gemini. The agent does not log its search plan or relevance decisions.

## Tests

Run `python -m pytest tests -q` from `backend`. Set `TEST_DATABASE_URL`
to an asyncpg test URL with schema creation privileges to include the
PostgreSQL insertion, duplicate handling and HTTP response checks in an
isolated schema. From `frontend`, run `flutter test test/external_jobs_test.dart`
to check the provider and refresh behavior.
