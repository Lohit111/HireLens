# External jobs

The [standalone Job Explorer](../job_explorer/README.md) imports jobs into
PostgreSQL. The backend reads the same database and serves saved job links
through `GET /api/background/external-jobs`. Flutter uses
`GET /api/background/external-jobs?details=true` to retrieve each job's
`id`, `link`, `description`, `posted_on` and `other_blob` metadata, newest first.
Start the backend before deploying the updated app to migrate existing listings.
