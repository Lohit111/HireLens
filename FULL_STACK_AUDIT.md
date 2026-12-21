# HireLens functionality, validation and data changes

This is a source review of the Flutter app, FastAPI routes, SQLAlchemy models and workers. It describes the checked-out code, not the contents or constraints of a running database. Paths below omit the common `/api` prefix except for `/health`. “Read only” means no PostgreSQL write. Local files, device actions and external services are called out separately.

## How to interpret validation

- Flutter controls what a signed-in user sees. The business APIs accept supplied identifiers without authenticating the caller. A query filtered by employer or candidate ID limits the rows returned but does not establish who is making the request. The local autofill controls have separate host checks.
- FastAPI parses UUIDs, typed parameters, required request bodies and enums before the handler. Invalid input normally returns 422. The models use ordinary Pydantic parsing unless noted. Most list endpoints default to integer `limit=100` and `offset=0` without explicit range checks. Flutter requests additional pages for active jobs, employer jobs and candidate interviews until it gets fewer than 100 rows.
- PostgreSQL model definitions use generated UUID primary keys. Users, jobs and interviews get creation timestamps. Job employer IDs reference users. Interview candidate and job IDs reference users and jobs. All three foreign keys cascade on parent deletion. They enforce existence, not user roles. No business route deletes a user, job or interview.
- Unless stated otherwise, validation failures before a write leave the database unchanged. A later error cannot undo a previous commit. Filesystem operations and PostgreSQL commits are separate.

## 1. Shared functions for both roles

| Function and endpoint | Checks and behavior | Data changes |
|---|---|---|
| Register · `POST /users/register` | Flutter rejects empty name or email using `isEmpty`, without trimming. Role defaults to candidate. API requires string name and email and role `candidate` or `employer`. Exact existing email gives 400. No email syntax, password, verification or nonblank string check on the server. Database requires unique email, non-null name and email, each up to 255 characters. | Insert `users(id,name,email,role,created_at)`. Résumé, additional info and token initially null. Save email on device and attempt a separate token update. |
| Login · `GET /users/{email}` | Flutter requires a nonempty email. Server looks up the supplied email directly, with no case normalization or proof of identity. Missing user gives 404. The returned role selects the screens. | User lookup is read only. Save `user_email` in SharedPreferences and attempt token registration. |
| Restore session and view profile | On startup a saved email triggers the same lookup. Lookup failure clears the saved email. Profile headers use the current user. | Same optional token write as login. Profile display itself is read only. |
| Register device · `POST /users/{user_id}/fcm-token` | Flutter skips a null token and tolerates registration failure. API requires a string, rejects empty or all-whitespace tokens with 400 and unknown users with 404. No check that the token belongs to the caller. | Replace `users.fcm_token` with the supplied token. One field per user. |
| Settings, notifications and logout | Switch changes local widget state and shows a message. Logout clears the in-memory user and saved email. | No database write. Neither operation removes the stored FCM token. The switch does not control backend notifications. |

Sources include [login](frontend/lib/screens/login_screen.dart), [user provider](frontend/lib/providers/user_provider.dart), [home](frontend/lib/screens/home_screen.dart), [users API](backend/api/users.py) and [user model](backend/models/user.py).

## 2. Employer

| Function and endpoint | Checks and behavior | Data changes |
|---|---|---|
| Create job · `POST /jobs` | Flutter rejects empty title or description, but whitespace passes. It trims comma-separated topics and drops empty entries. Question count defaults to 5 and accepts 1–20. API requires employer UUID, string title and description and a rubric with a criteria list, topics list and an optional integer max_questions (1-20, default 5). No server check of role, nonblank text, criterion structure or weight sum. Database requires existing user, title up to 255 characters and non-null description and rubric. | Insert `jobs(id,employer_id,title,description,rubric,is_active=true,created_at)`. Commit before scheduling matching. No interview or ranking is created. |
| View own jobs · `GET /jobs/employer/{employer_id}` | Filter by employer UUID, newest first, both active and inactive. No role or user existence check. No matches gives an empty list. | Read only. The Jobs tab shows every job, newest first. |
| View dashboard totals · `GET /users/count/role/{role}` | Role must be a valid enum. Dashboard requests the global candidate count. The dashboard loads employer jobs and results per job. Dashboard sums all attempts, regardless of status. | Read only. No stored counters. Failure loading one results request can prevent the overview from rendering. |
| View job · `GET /jobs/{job_id}` | API requires an existing job UUID or returns 404. No ownership or active-state check. Employer detail screen opens with the selected job already loaded. | Read only. |
| Edit job · `PATCH /jobs/{job_id}` | Flutter requires nonempty title and description. Discarding edits does not save. API accepts optional title, description, rubric and active flag, ignores null fields, requires existing job or returns 404. Same rubric shape as create. No owner check. | Update only supplied non-null `jobs` columns. No rematching or automatic rescoring. |
| Activate or deactivate · `PATCH /jobs/{job_id}/status` | Requires boolean query parameter `is_active` and existing job or 404. No role or owner check. | Update `jobs.is_active`. Inactive jobs disappear from active listings. Existing interviews remain. |
| View rankings · `GET /interviews/job/{job_id}/results?employer_id=…` | Rankings widget checks current user, employer role and matching job owner. API joins interviews, users and jobs by job ID and supplied employer ID. A mismatched owner or missing job yields no rows. Returns all attempts with names, transcripts, status, overall and criterion scores. | Read only. No rank column. The employer overview also uses this endpoint. |
| Sort, filter, refresh and inspect a transcript | Only processed attempts with a score for the selected metric get a rank. Each minimum must pass, with missing scores treated as −1. Sort descending, then by name and attempt ID. Equal scores share rank, e.g. 1, 1, 3. Other qualifying attempts appear unranked. Refresh repeats the request. Transcript opens from the returned data. | Read only. Filters and order are local. |
| Alternate API · `GET /interviews/job/{job_id}/ranked` | Filters by job ID and processed status. Non-null scores first, highest first, then earliest creation time. No employer parameter. This is separate from the rankings widget. | Read only. |

The create form presets Technical Skills 40%, Problem Solving 30%, Communication 20% and Team Collaboration 10%, each out of 100. These are Flutter defaults. Backend clients can submit a different rubric.

Sources include [employer screens](frontend/lib/screens/employer), [job API](backend/api/jobs.py), [job model](backend/models/job.py) and [rankings](frontend/lib/screens/employer/candidate_rankings.dart).

## 3. Candidate

| Function and endpoint | Checks and behavior | Data changes |
|---|---|---|
| Upload or replace résumé · `POST /users/{user_id}/resume` | Android PDF picker must return a path and Flutter needs a current user ID. Multipart field is `file`. API accepts MIME type application/pdf **or** filename ending in .pdf ignoring case. Rejects wrong type or more than 5,242,880 bytes with 400, unknown user with 404. No candidate-role check, PDF parsing or minimum size requirement here. | Write or overwrite `backend/storage/resumes/{user_id}/resume.pdf` first. Set `users.resume` to `resumes/{user_id}/resume.pdf` and commit. Flutter updates its user. Replacing a file can leave the same path. No automatic matching or scoring. |
| View or save extra autofill details · `GET /users/{user_id}/autofill-details` and `PATCH /users/{user_id}/autofill-details` | Both require an existing candidate or 404. Save takes a required nullable string field `additional_info`. Strip surrounding whitespace. Null or blank clears it. No explicit length cap. | GET is read only. PATCH updates `users.additional_info` to trimmed text or SQL NULL. |
| Browse jobs and view details · `GET /jobs` | Only active jobs, newest first. Flutter also loads the signed-in candidate’s interviews and associates the newest attempt with each job. Details use the selected job and attempt. No résumé required to browse. | Read only. Opening details does not apply or create an interview. |
| Start · `POST /interviews` | Flutter disables start for any existing attempt and requires a non-null résumé path. API requires candidate and job UUIDs, checks both records exist or 404, then rejects an existing pair with 400. It does not verify candidate role, résumé, active job or caller identity. There is no unique database constraint on the pair, so concurrent starts can race. | Insert `interviews(id,candidate_id,job_id,conversation=[],status='started',created_at)` with null evaluation and score. Commit before the first question. |
| Get next question · `POST /interviews/{interview_id}/next-question` | Requires interview, job and candidate or 404. Any status other than started gives 400. Reuse the last unanswered question before checking the limit. Otherwise reject if conversation length reaches the rubric limit, default 5. Missing generated question gives 500. | Status stays `started`. The response includes the job question count. A new question appends number, question, topic, difficulty, reasoning, feedback, topics covered and `answer=null` to `interviews.conversation`, then commits. Reusing a pending question does not append another. |
| Answer · `POST /interviews/{interview_id}/answer` | Flutter rejects a trimmed empty answer. API requires a nonblank string. Unknown interview gives 404. Non-started interview, empty conversation or already answered last turn gives 400. | Replace the last turn’s null answer and commit the JSON array. Status stays unchanged. API calculates `has_next_question` against the job limit. |
| Finish · `POST /interviews/{interview_id}/submit` | Unknown interview gives 404. Requires a started interview with exactly the configured number of turns and nonblank answers. | Commit `status='processing'` and schedule scoring once. No immediate score. |
| View own interviews · `GET /interviews?candidate_id=…` | Required candidate UUID. Filter by candidate, newest first, all statuses. No ownership check. Empty list if none. | Read only. |
| View interview details · `GET /interviews/{interview_id}` and `GET /jobs/{job_id}` | Direct interview lookup requires an existing UUID or 404. Screen uses the selected interview snapshot and fetches its job. Status, conversation and available evaluation come from that snapshot. | Read only. No live polling. Leaving mid-interview prevents another start, and the details screen has no resume action. |
| Browse external links · `GET /background/external-jobs` | Returns every stored link sorted by URL, without a candidate filter. Flutter requires HTTP or HTTPS, nonempty host and no embedded user information before opening an external browser. | Read only. Refresh reloads links. Opening a link creates no application record. An Android Chrome switch can separately trigger autofill. |

Flutter displays the question number and total from the API. Answer saves each intermediate answer. Submit Interview saves the last answer then submits when has_next_question is false. Feedback appears when present. Question details expands to show covered topics and the question explanation.

Sources include [candidate screens](frontend/lib/screens/candidate), [interview API](backend/api/interviews.py), [interview model](backend/models/interview.py), [storage](backend/services/storage.py) and [Android picker](frontend/android/app/src/main/kotlin/com/example/hirelens/MainActivity.kt).

## 4. Background processes and agent calls

### Startup and shutdown

- [Server startup](backend/main.py) requires a database URL and successful initialization. [Database initialization](backend/models/database.py) creates missing registered tables and explicitly adds `users.additional_info TEXT` if missing. It does not reconcile other existing columns or constraints. No demo rows are seeded here.
- Firebase initialization is optional. Server startup launches the discovery supervisor and autofill monitor. Shutdown cancels managed workers and disposes the database engine. `GET /health` returns a fixed status without testing database or worker availability.
- Flutter initializes Firebase and messaging, then restores the saved email. Foreground notification display and opening a message have no database write. Login’s token update is separate.

### Job matching and push notifications

1. Job creation schedules a FastAPI task after commit with a fresh database session. The automatic scan takes the newest 100 candidate users with a non-null résumé, offset 0. It does not page through the rest. `POST /matcher/scan-job/{job_id}` runs the service on demand with integer limit and offset. Missing job gives 404 on the manual path. Neither path requires an active job.
2. Resolve résumé text from the stored PDF or existing plain text. Missing extractable text skips evaluation and records a zero-score poor fit in the in-memory response. The matcher evaluates the job and résumé. Model failure has a non-notifying fallback.
3. The prompt asks for notification at a match score of at least 70. The service checks the returned `should_notify` boolean and a present FCM token. It does not independently enforce the score threshold. A false notification-service return is not checked before incrementing the sent count. That count is not proof of delivery.
4. **Database changes** — none beyond the original job insert. No match, application, notification history or interview is saved. A failed run leaves the job intact. Manual repeats can repeat notifications.

Sources include [matcher](backend/services/matcher_service.py), [agent wrappers](backend/services/agents.py), [manual route](backend/api/matcher.py) and [notifications](backend/services/notifications.py).

### Question generation during the request

The next-question API waits for generation. It supplies the job description, required topics, question limit, résumé text and conversation. The [question graph](backend/services/agent_graphs/questioning.py) checks the limit, assigns the sequential number, forces an easy first question and checks blank or duplicate text using trimmed, case-insensitive comparison. It normalizes topics, falls back to the target topic or difficulty as needed and fills missing reasoning. Allowed difficulties are easy, medium and hard. It retries validation errors up to twice. Some errors, including repeated text, can pass after retries are exhausted. The graph itself makes no database write. The API commits status and conversation as described above.

### Interview scoring after submit

1. The background task receives the conversation at submission and reloads the interview and job. Missing rows stop the task. It reads the candidate résumé when available and can continue without résumé text. The job rubric is read at scoring time.
2. The [scoring graph](backend/services/agent_graphs/scoring.py) skips blank criterion names, floors negative weights at zero and replaces nonpositive or missing maximum scores with 100. If nothing remains it uses Overall Performance out of 100. Positive total weights are normalized. All-zero weights become equal. Malformed objects can still raise errors because the API only required a list.
3. Match returned names case-insensitively. Retry missing criteria up to twice, then use zero for missing scores. Clamp each to its criterion maximum and zero minimum. For each criterion add `100 × clamped score / maximum × normalized weight`. Clamp total to 0–100 and round to two decimals.
4. **Database changes** — one commit updates the existing interview’s `evaluation` JSON (scores, weighted_total, feedback, summary, strengths, weaknesses), `score` (weighted_total) and `status='processed'`. No ranking row is inserted. Missing evaluation or an exception leaves the previously committed processing state. No failed status, automatic recovery queue or durable scoring job is defined.

### External job discovery

1. [Discovery](backend/services/discovery-agent/background.py) uses the configured `HIRELENS_CANDIDATE_ID`, independently of Flutter login. Missing or malformed UUID disables the worker. A host file lock selects one worker. Startup searches are off unless `HIRELENS_DISCOVERY_ON_STARTUP=true`.
2. `POST /background/discovery` needs a configured UUID or returns 503. It writes a new request ID to a local control file and returns 202. It does not check the database at enqueue time. The worker polls every five seconds. Only a new request with an existing candidate-role user and readable, nonempty résumé triggers a search. It marks the request handled before calling discovery, with a 180-second timeout. A failed search needs another trigger.
3. The [search plan](backend/services/discovery-agent/discovery.py) uses résumé text, up to three nonblank role titles of at most 70 characters each. [Search](backend/services/discovery-agent/job_search.py) can use Brave for the first two titles and up to five configured Lever boards. Board IDs must match the permitted name pattern. Board results need a title keyword match. Up to 16 distinct posting URLs are considered. Posting URLs must match the Lever host, board and UUID pattern. The official API must return the expected application URL. A model selects relevant posting indices.
4. [Persistence](backend/services/discovery-agent/application_links.py) requires an HTTP(S) URL with a dotted host, no credentials, whitespace or backslashes. **Database changes** — insert a generated UUID and normalized unique link into `external_jobs` per accepted URL. Duplicate links do nothing. Invalid links and failed inserts create no row. Old links are not cleared. The table has no candidate ID. All candidates see the same list.

### Android autofill

- **Manual control.** [Autofill API](backend/api/autofill.py) requires local client and URL hosts and a local Origin hostname if supplied. Allowed hosts are localhost, 127.0.0.1 and ::1. Other requests get 403. All controls require a configured candidate UUID or 503. `POST /autofill` accepts an optional serial of 1–128 letters, digits or `_.:-`, a dotted package name with alphanumeric or underscore segments, strict boolean allow_submit default false, and 1–60 steps default 25. ADB unavailable gives 503. An ambiguous or unauthorized device or busy run lock gives 409. Accepted starts return 202.
- **Automatic control.** The [monitor](backend/services/auto-fill-agent/runner.py) defaults on unless `HIRELENS_AUTO_CHROME` is set away from true. It polls once a second for one authorized device and a transition from another known foreground app into Chrome. It starts up to 100 steps with submission disabled. Leaving Chrome or changing the device cancels that automatic run. This check is package-based and does not require a discovered job URL.
- **Execution.** The [profile loader](backend/services/candidate.py) requires a candidate-role user. A résumé is optional for autofill. The [runner](backend/services/auto-fill-agent/autofill.py) sends the name, email, resolved résumé text, optional extra information, prior action and current screenshot to the model. It verifies the expected foreground package, checks cancellation and validates the screenshot’s PNG header and minimum length. Each decision has a 60-second timeout and the run has a 600-second timeout.
- **Action validation.** Strict typed fields, no extras. Both coordinates must appear together in 0–1000. Swiping cannot include coordinates. Typing or submitting requires coordinates and cannot be combined. [ADB text checks](backend/services/auto-fill-agent/adb.py) require nonblank printable ASCII, at most 300 characters, without a percent sign. A submit action marked by the model stops for review unless explicitly allowed. This depends on correct action classification. A submit tap is not confirmation that an external application succeeded.
- **Status and stop.** `GET /autofill` reads the current control file or returns idle. `DELETE /autofill` writes a stop request for the running ID or returns the existing state. **Database changes** — none. Run IDs, progress, stop requests and outcomes use [local files](backend/services/worker_control.py) under `backend/storage/background`. Device taps, typing, scrolling and possible external form submission occur outside PostgreSQL.

## 5. What the stored data can establish

| Question | Reliable interpretation |
|---|---|
| Did someone apply? | An interview row establishes a start. There is no separate internal application row. |
| Was it submitted? | New interviews remain `started` until submitted. Older `processing` rows may also represent unfinished sessions. A populated score and `processed` indicate successful scoring. |
| How many interviews are ranked? | Count processed attempts with the selected score after filters. Dashboard totals also include unranked attempts. |
| Was a notification delivered? | The database stores a token, with no delivery receipt. |
| Was an external application submitted? | A stored external URL demonstrates discovery only. Autofill run files can record a tap but no confirmed application outcome. |
