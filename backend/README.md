# HireLens Backend

AI-powered recruitment and interview screening platform.

See [Job discovery](BACKGROUND.md) for worker setup,
supported sources and test instructions.
See [application setup](API.md#start-an-external-application) for the in-app application flow.

## Project Structure

```
backend/
├── models/
│   ├── __init__.py        # Model exports
│   ├── database.py        # Database configuration and session management
│   ├── enums.py           # Enums (UserRole, InterviewStatus)
│   ├── user.py            # User model and CRUD operations
│   ├── job.py             # Job model and CRUD operations
│   └── interview.py       # Interview model and CRUD operations
├── main.py                # FastAPI application setup
├── requirements.txt       # Python dependencies
├── .env.example           # Environment variables template
├── .gitignore             # Git ignore rules
└── README.md              # This file
```

## Setup Instructions

### 1. Create a Virtual Environment

**On Windows (PowerShell):**
```powershell
python -m venv venv
.\venv\Scripts\Activate.ps1
```

**On macOS/Linux:**
```bash
python3 -m venv venv
source venv/bin/activate
```

### 2. Install Dependencies

```bash
pip install -r requirements.txt
python -m playwright install chromium
```

### 3. Configure PostgreSQL Connection

Copy `.env.example` to `.env` and update with your PostgreSQL credentials:

```bash
cp .env.example .env
```

**Edit `.env`:**
```
DATABASE_URL=postgresql+asyncpg://username:password@hostname:5432/database_name
```

**For Supabase:**
- Navigate to your Supabase project settings
- Copy the connection URL from the "Database" section
- Ensure the URL uses `postgresql+asyncpg://` protocol
- Update the `.env` file with your URL

### 4. Initialize the Database

```bash
python -c "import asyncio; from models.database import init_db; asyncio.run(init_db())"
```

This creates all tables defined in the SQLAlchemy models without dropping existing tables.

### 5. Start the FastAPI Server

```bash
uvicorn main:app --workers 1
```

The API will be available at `http://localhost:8000`

The [application assistant](API.md#start-an-external-application) uses
in-memory sessions and one headless Chromium instance per active attempt.
Use one server process without auto-reload. Configure `GOOGLE_API_KEY` or
`GEMINI_API_KEY` and `GEMINI_MODEL` in the backend environment. Gemini
receives candidate details, resume text, voluntary notes, non-private
answer history and masked form screenshots. If drafting fails, the assistant
uses direct facts and asks the candidate for remaining answers.

Use the assistant only on a trusted local system. The existing sign-in flow
does not verify ownership of the supplied candidate ID. The browser targets
public HTTPS listings with standard form controls and English navigation.
Sites with CAPTCHA, complex login challenges, custom controls, or additional
required documents may need manual completion. Closing the session screen
requests cancellation. Confirmed profile updates survive cancellation.

**API Documentation:**
- Swagger UI: `http://localhost:8000/docs`
- ReDoc: `http://localhost:8000/redoc`

## Using the ORM Methods

### Importing Models and CRUD Functions

```python
from sqlalchemy.ext.asyncio import AsyncSession
from fastapi import Depends
from models.user import create_user, get_user_by_email, UserRole
from models.database import get_db


@app.post("/users")
async def create_new_user(
    name: str,
    email: str,
    db: AsyncSession = Depends(get_db),
):
    user = await create_user(
        db,
        name=name,
        email=email,
        role=UserRole.CANDIDATE,
    )
    await db.commit()
    return {"id": user.id, "email": user.email}
```

### Available CRUD Functions

**User Model** (`models.user`):
- `create_user()` - Create a new user
- `get_user_by_id()` - Get user by UUID
- `get_user_by_email()` - Get user by email
- `get_users_by_role()` - Get all users with a specific role
- `get_candidates_with_resumes()` - Get candidates with uploaded resumes
- `update_user()` - Update user fields
- `update_resume()` - Update candidate's resume path
- `update_fcm_token()` - Update Firebase Cloud Messaging token

**Job Model** (`models.job`):
- `create_job()` - Create a new job posting
- `get_job_by_id()` - Get job by UUID
- `get_active_jobs()` - Get all active jobs
- `get_jobs_by_employer()` - Get jobs created by an employer
- `update_job()` - Update job fields
- `set_job_active_status()` - Set job active/inactive

**Interview Model** (`models.interview`):
- `create_interview()` - Create an interview record
- `get_interview_by_id()` - Get interview by UUID
- `get_interview_by_candidate_and_job()` - Get interview for a candidate-job pair
- `get_interviews_by_candidate()` - Get all interviews for a candidate
- `get_interviews_by_job()` - Get all interviews for a job
- `get_interviews_by_status()` - Get interviews by status
- `update_conversation()` - Update interview conversation
- `update_interview_status()` - Update interview status
- `update_interview_evaluation()` - Update evaluation and score
- `get_ranked_interviews_by_job()` - Get processed interviews ranked by score

## Transaction Management

The ORM methods handle session operations as follows:

### Flushing Changes
CRUD methods **flush** changes to the session, allowing you to:
- Inspect the modified object (e.g., auto-generated IDs)
- Use the object in subsequent operations
- Keep transaction ownership with your endpoint

```python
@app.post("/interviews")
async def start_interview(
    candidate_id: uuid.UUID,
    job_id: uuid.UUID,
    db: AsyncSession = Depends(get_db),
):
    interview = await create_interview(
        db,
        candidate_id=candidate_id,
        job_id=job_id,
    )
    # interview.id is available here
    await db.commit()
    return {"interview_id": interview.id}
```

### Atomic Updates
When updating related fields (e.g., evaluation + score + status), use a single transaction:

```python
@app.post("/interviews/{interview_id}/evaluate")
async def save_evaluation(
    interview_id: uuid.UUID,
    evaluation: dict,
    score: float,
    db: AsyncSession = Depends(get_db),
):
    interview = await update_interview_evaluation(
        db,
        interview_id,
        evaluation,
        score,
    )
    # Evaluation, score, and status (PROCESSED) updated within same flush
    await db.commit()
    return {"status": interview.status, "score": interview.score}
```

### Committing Transactions
Your FastAPI endpoints are responsible for calling `await db.commit()`:

```python
@app.post("/users")
async def create_user(data: UserCreate, db: AsyncSession = Depends(get_db)):
    user = await create_user(db, name=data.name, email=data.email, role=data.role)
    await db.commit()  # Caller commits the transaction
    return {"id": user.id}
```

## Model Documentation

### User
- **Table:** `users`
- **Fields:** id (UUID), name, email (unique), role (EMPLOYER/CANDIDATE), resume (nullable), fcm_token (nullable), created_at
- **Relationships:** One employer to many jobs, one candidate to many interviews

### Job
- **Table:** `jobs`
- **Fields:** id (UUID), employer_id (FK), title, description, rubric (JSONB), is_active, created_at
- **Relationships:** Belongs to employer, has many interviews

### Interview
- **Table:** `interviews`
- **Fields:** id (UUID), candidate_id (FK), job_id (FK), conversation (JSONB), evaluation (JSONB, nullable), score (nullable), status (STARTED/PROCESSING/PROCESSED), created_at
- **Relationships:** Belongs to candidate and job

## Environment Variables

- `DATABASE_URL`: PostgreSQL connection URL (required)
  - Format: `postgresql+asyncpg://username:password@hostname:5432/database_name`

## Development

### Running Tests
Currently, no test suite is configured. To add tests, use `pytest` with async support (`pytest-asyncio`).

### Database Migrations
Database schema is managed through SQLAlchemy models. For production migrations, consider using Alembic.

### Logging
Logs are configured to INFO level. Adjust in `main.py` as needed.

## Notes

- Database connections use connection pooling (10 pool size, 20 overflow)
- All timestamps are timezone-aware UTC
- PostgreSQL enums are used for `UserRole` and `InterviewStatus`
- JSONB is used for rubric, conversation, and evaluation storage
- All CRUD methods are async and work with `AsyncSession`
- SSL support is configured for cloud-hosted databases

## Support

For issues or questions, please refer to the SQLAlchemy documentation:
- [SQLAlchemy 2.0 ORM](https://docs.sqlalchemy.org/en/20/orm/)
- [FastAPI Dependency Injection](https://fastapi.tiangolo.com/tutorial/dependencies/)
- [AsyncPG](https://magicstack.github.io/asyncpg/current/)
