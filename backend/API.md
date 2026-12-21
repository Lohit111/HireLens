# HireLens API Documentation

Base URL: `/api`

## Users

### Register User

```
POST /api/users/register
```

**Request:**

```json
{
  "name": "string",
  "email": "string",
  "role": "employer|candidate"
}
```

**Response:** `200 OK`

```json
{
  "id": "uuid",
  "name": "string",
  "email": "string",
  "role": "employer|candidate",
  "resume": null,
  "fcm_token": null,
  "created_at": "2026-12-13T10:00:00Z"
}
```

---

### Get User by Email

```
GET /api/users/{email}
```

**Response:** `200 OK`

```json
{
  "id": "uuid",
  "name": "string",
  "email": "string",
  "role": "employer|candidate",
  "resume": "resumes/{user_id}/resume.pdf",
  "fcm_token": null,
  "created_at": "2026-12-13T10:00:00Z"
}
```

---

### Upload Resume

```
POST /api/users/{user_id}/resume
Content-Type: multipart/form-data
```

**Request:**

```
file: <PDF file (max 5 MB)>
```

**Response:** `200 OK`

```json
{
  "user_id": "uuid",
  "resume_path": "resumes/{user_id}/resume.pdf",
  "message": "Resume uploaded successfully"
}
```

---

## Jobs

### Create Job

```
POST /api/jobs
```

**Request:**

```json
{
  "employer_id": "uuid",
  "title": "string",
  "description": "string",
  "rubric": {
    "criteria": [
      {
        "name": "string",
        "weight": 0.3,
        "max_score": 100
      }
    ],
    "required_topics": ["topic1", "topic2"],
    "max_questions": 5
  }
}
```

**Response:** `200 OK`

```json
{
  "id": "uuid",
  "employer_id": "uuid",
  "title": "string",
  "description": "string",
  "rubric": {...},
  "is_active": true,
  "created_at": "2026-12-13T10:00:00Z"
}
```

---

### Get Job

```
GET /api/jobs/{job_id}
```

**Response:** `200 OK` (Job object)

---

### List Active Jobs

```
GET /api/jobs?limit=100&offset=0
```

**Response:** `200 OK` (array of Job objects)

---

### Get Employer's Jobs

```
GET /api/jobs/employer/{employer_id}?limit=100&offset=0
```

**Response:** `200 OK` (array of Job objects)

---

### Update Job

```
PATCH /api/jobs/{job_id}
```

**Request:** (all fields optional)

```json
{
  "title": "string",
  "description": "string",
  "rubric": {...},
  "is_active": true
}
```

**Response:** `200 OK` (updated Job object)

---

### Set Job Status

```
PATCH /api/jobs/{job_id}/status?is_active=true
```

**Response:** `200 OK` (updated Job object)

---

## Interviews

### Start Interview

```
POST /api/interviews
```

**Request:**

```json
{
  "candidate_id": "uuid",
  "job_id": "uuid"
}
```

**Response:** `200 OK`

```json
{
  "id": "uuid",
  "candidate_id": "uuid",
  "job_id": "uuid",
  "conversation": [],
  "evaluation": null,
  "score": null,
  "status": "started",
  "created_at": "2026-12-13T10:00:00Z"
}
```

---

### Get Interview

```
GET /api/interviews/{interview_id}
```

**Response:** `200 OK` (Interview object)

---

### List Candidate's Interviews

```
GET /api/interviews?candidate_id=uuid&limit=100&offset=0
```

**Response:** `200 OK` (array of Interview objects)

---

### Get Next Question

```
POST /api/interviews/{interview_id}/next-question
```

Calls Questioning Agent to generate next adaptive question.
The interview stays `started` during questioning. An unanswered question is returned again on retry. Both new and pending questions include the job's `max_questions` (1-20, default 5 when omitted).

**Response:** `200 OK`

```json
{
  "question_number": 1,
  "max_questions": 5,
  "question": "Tell me about your experience with...",
  "topic": "systems_design",
  "difficulty": "medium",
  "reasoning": "Building on your resume mentioning distributed systems",
  "feedback": "Great, now let's explore...",
  "topics_covered": ["systems_design"]
}
```

---

### Submit Answer

```
POST /api/interviews/{interview_id}/answer
```

**Request:**

```json
{
  "answer": "string"
}
```

**Response:** `200 OK`

```json
{
  "interview_id": "uuid",
  "question_number": 1,
  "message": "Answer recorded",
  "has_next_question": true
}
```

---

### Submit Interview for Scoring

```
POST /api/interviews/{interview_id}/submit
```

Requires a started interview with exactly the configured number of questions and a nonblank answer to each. Save the final answer through `/answer` before calling this endpoint. Once submitted, further questions, answers and submissions are rejected.
Triggers Scoring Agent asynchronously (background task).
Returns immediately with status = `processing`.

**Response:** `200 OK`

```json
{
  "id": "uuid",
  "candidate_id": "uuid",
  "job_id": "uuid",
  "conversation": [...],
  "evaluation": null,
  "score": null,
  "status": "processing",
  "created_at": "2026-12-13T10:00:00Z"
}
```

**Background Task:**

- Calls Scoring Agent with completed conversation
- Updates Interview.evaluation, Interview.score
- Sets status to `processed`
- Frontend polls `/api/interviews/{interview_id}` to get updated results

---

### Get Ranked Interviews for Job

```
GET /api/interviews/job/{job_id}/ranked?limit=100&offset=0
```

Returns only `processed` interviews, ranked by score (highest first).

**Response:** `200 OK` (array of Interview objects)

---

## Health Check

```
GET /health
```

**Response:** `200 OK`

```json
{
  "status": "ok",
  "service": "hirelens-backend"
}
```

---

## Error Responses

All error responses follow this format:

```json
{
  "detail": "Error message"
}
```

Common status codes:

- `400 Bad Request` - Validation error or business logic error
- `404 Not Found` - Resource not found
- `500 Internal Server Error` - Server error

---

## Interview Flow

### Candidate Perspective

1. **Start Interview**

   ```
   POST /api/interviews
   ```

2. **Get First Question**

   ```
   POST /api/interviews/{id}/next-question
   ```

3. **Loop: Answer → Next Question**

   ```
   POST /api/interviews/{id}/answer
   POST /api/interviews/{id}/next-question (if has_next_question=true)
   ```

4. **Submit for Scoring**

   ```
   POST /api/interviews/{id}/submit
   ```

   Returns `processing` status

5. **Poll for Results** (Frontend responsibility)
   ```
   GET /api/interviews/{id}
   ```
   When status becomes `processed`, evaluation/score available

### Employer Perspective

1. **Create Job**

   ```
   POST /api/jobs
   ```

2. **View All Candidates' Completed Interviews**

   ```
   GET /api/interviews/job/{job_id}/ranked
   ```

   Returns candidates ranked by interview score

3. **View Individual Interview**
   ```
   GET /api/interviews/{interview_id}
   ```

---

## Background Tasks

### Scoring Interview

- Triggered after interview submission
- Calls Scoring Agent asynchronously
- Updates Interview with evaluation, score, and status
- **Frontend polls** to detect completion (non-blocking)

---

## File Storage

### Resume Upload

- Bucket: `resumes` (Supabase)
- Path: `{user_id}/resume.pdf`
- File type: PDF only
- Max size: 5 MB
- Access: Private (authenticated Supabase client only)

---

## Environment Variables

```
DATABASE_URL=postgresql+asyncpg://...
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_KEY=your-anon-key
```

---

## Notes

- All UUIDs are returned as strings
- All timestamps are ISO 8601 format (UTC)
- Resume path stored in User.resume is the full path: `resumes/{user_id}/resume.pdf`
- Scoring is asynchronous; use polling to detect completion
- No authentication required (trust client on registration)
