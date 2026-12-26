# HireLens Database Models & AI Agents Schema

## Database Models

### User

```
{
  id: UUID (primary key)
  name: String
  email: String (unique, indexed)
  role: Enum[EMPLOYER, CANDIDATE]
  resume: String | null (storage path)
  additional_info: Text | null (optional candidate notes for autofill)
  fcm_token: String | null
  created_at: DateTime (UTC)
}
```

### External job

The shared `external_jobs` table uses the link for imports and a stable UUID for applications.

| Column | PostgreSQL type | Meaning |
|---|---|---|
| id | uuid unique | Generated once per listing |
| link | text unique | Application or posting URL |
| description | text not null | Listing description, empty when unavailable |
| posted_on | timestamptz not null | Source publication time, defaults to now() |
| other_blob | jsonb not null | Job metadata including source, defaults to {} |

### External application

The `applications` table has a UUID primary key `id`, foreign keys `uid`
and `externaljobid` referencing `users.id` and `external_jobs.id`, and a
`status` string initially set to `started`. The combination of `uid` and
`externaljobid` is unique.

### Job

```
{
  id: UUID (primary key)
  employer_id: UUID (FK → User.id, indexed)
  title: String
  description: String
  rubric: JSONB {
    criteria: [
      {
        name: String
        weight: Float
        max_score: Float
      }
    ]
    required_topics: [String]
    max_questions: Int
  }
  is_active: Boolean (default: true)
  created_at: DateTime (UTC)
}
```

### Interview

```
{
  id: UUID (primary key)
  candidate_id: UUID (FK → User.id, indexed)
  job_id: UUID (FK → Job.id, indexed)
  conversation: JSONB [
    {
      question_number: Int
      question: String
      topic: String
      difficulty: Enum[easy, medium, hard]
      reasoning: String | null (explanation of question selection)
      feedback: String | null (constructive feedback on answer)
      topics_covered: [String] (topics addressed so far)
      answer: String | null
    }
  ]
  evaluation: JSONB | null {
    scores: {
      [criteria_name]: Float
    }
    feedback: String
    summary: String
  }
  score: Float | null (0-100)
  status: Enum[STARTED, PROCESSING, PROCESSED] (indexed)
  created_at: DateTime (UTC)
}
```

---

## AI Agents

### 1. Matcher Agent

#### Input

```
{
  candidate_id: UUID
  job_id: UUID
  candidate_resume: String (text content)
  job_description: String
  job_rubric: JSONB
}
```

#### Output

```
{
  match_score: Float (0-100)
  matched_skills: [String]
  missing_skills: [String]
  recommendation: Enum[STRONG_FIT, GOOD_FIT, MODERATE_FIT, POOR_FIT]
  reasoning: String
}
```

---

### 2. Questioning Agent

#### Input

```
{
  interview_id: UUID
  job_id: UUID
  job_description: String
  job_rubric: JSONB {
    required_topics: [String]
    max_questions: Int
  }
  candidate_resume: String (text content)
  current_conversation: [
    {
      question_number: Int
      question: String
      topic: String
      difficulty: String
      answer: String | null
    }
  ]
}
```

#### Output

```
{
  question_number: Int
  question: String
  topic: String (from required_topics)
  difficulty: String (easy, medium, hard)
  reasoning: String (why this question at this point)
  feedback: String | null (constructive feedback)
  topics_covered: [String] (topics addressed so far)
}
```

#### Flow

1. Generate initial questions (up to max_questions)
2. Adapt subsequent questions based on:
   - Previous answers quality
   - Topics already covered
   - Candidate performance level
   - Remaining required topics
3. Mark interview as PROCESSING when conversation active
4. Return final batch when complete

---

### 3. Scoring Agent

#### Input

```
{
  interview_id: UUID
  job_id: UUID
  job_rubric: JSONB {
    criteria: [
      {
        name: String
        weight: Float
        max_score: Float
      }
    ]
  }
  conversation: [
    {
      question_number: Int
      question: String
      topic: String
      difficulty: String
      answer: String
    }
  ]
}
```

#### Output

```
{
  scores: {
    [criteria_name]: Float
  }
  weighted_total: Float (0-100)
  feedback: String
  summary: String
  strengths: [String]
  weaknesses: [String]
}
```

#### Flow

1. Receive completed interview (all questions answered)
2. Evaluate against job rubric criteria
3. Calculate weighted score
4. Generate feedback
5. Return evaluation structure
6. Backend updates Interview.evaluation, Interview.score, Interview.status = PROCESSED

---

## Data Flow

### Interview Lifecycle

```
1. STARTED
   ├─ User creates interview (candidate_id, job_id)
   ├─ Interview.status = STARTED
   └─ Interview.conversation = []

2. PROCESSING
   ├─ Questioning Agent generates questions
   ├─ Candidate answers questions
   ├─ Interview.conversation updated with Q&A
   └─ Interview.status = PROCESSING

3. PROCESSED
   ├─ All questions answered
   ├─ Scoring Agent evaluates
   ├─ Interview.evaluation = {scores, feedback, ...}
   ├─ Interview.score = final_score
   └─ Interview.status = PROCESSED
```

### Agent Integration Points

**Matcher Agent:**

- Called: When candidate applies to job
- Input: Resume + Job description + Rubric
- Output: Match recommendation (not stored in DB)
- Decision: Show job to candidate if match_score > threshold

**Questioning Agent:**

- Called: Interview STARTED → collect questions
- Called: After each answer → generate next question
- Input: Job rubric required_topics, candidate resume, conversation history
- Output: Next question (stored in Interview.conversation)
- Termination: When max_questions reached or all topics covered

**Scoring Agent:**

- Called: After all questions answered
- Input: Completed conversation, job rubric criteria
- Output: Evaluation with scores
- Action: Update Interview.evaluation, Interview.score, Interview.status = PROCESSED

---

## Pagination & Ranking

### List Queries

```
get_users_by_role(role, limit=100, offset=0) → [User]
get_jobs_by_employer(employer_id, limit=100, offset=0) → [Job]
get_interviews_by_candidate(candidate_id, limit=100, offset=0) → [Interview]
get_interviews_by_job(job_id, limit=100, offset=0) → [Interview]
get_interviews_by_status(status, limit=100, offset=0) → [Interview]
```

### Ranked Results

```
get_ranked_interviews_by_job(job_id, limit=100, offset=0) → [Interview]
Order:
  1. Status = PROCESSED (required)
  2. score DESC (non-null first)
  3. created_at ASC (tie-breaker)
```

---

## Enums

### UserRole

- EMPLOYER
- CANDIDATE

### InterviewStatus

- STARTED
- PROCESSING
- PROCESSED

### Difficulty

- easy
- medium
- hard

### Recommendation (Matcher Output)

- STRONG_FIT
- GOOD_FIT
- MODERATE_FIT
- POOR_FIT
