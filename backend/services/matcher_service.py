"""Matcher service for evaluating candidates against jobs."""

import uuid
from typing import Optional

from sqlalchemy.ext.asyncio import AsyncSession

from models.user import get_candidates_with_resumes
from models.job import get_job_by_id
from services.agents import get_matcher_agent
from services.storage import get_storage_service, resolve_candidate_resume_text
from services.notifications import send_notification_to_candidate


class MatcherService:
    """Service for matching candidates to jobs using AI."""

    async def scan_and_match_job(
        self,
        db: AsyncSession,
        job_id: uuid.UUID,
        limit: int = 100,
        offset: int = 0,
    ) -> dict:
        """Scan all candidates and match against a job."""
        print(f"\n{'='*80}")
        print(f"[MATCHER] SCAN STARTED - Job ID: {job_id}")
        print(f"{'='*80}\n")
        
        try:
            print(f"[MATCHER] Fetching job details...")
            job = await get_job_by_id(db, job_id)
            if not job:
                print(f"[MATCHER] ERROR: Job not found\n")
                return {
                    "error": f"Job not found: {job_id}",
                    "total_candidates_evaluated": 0,
                    "matched_candidates": 0,
                    "unmatched_candidates": 0,
                    "notifications_sent": 0,
                    "matches": [],
                }

            print(f"[MATCHER] Job found: {job.title}")

            print(f"[MATCHER] Fetching candidates with resumes...")
            candidates = await get_candidates_with_resumes(db, limit=limit, offset=offset)
            print(f"[MATCHER] Found {len(candidates)} candidates")

            print(f"[MATCHER] Initializing matcher agent...")
            matcher_agent = get_matcher_agent()
            storage_service = get_storage_service()

            matches = []
            matched_count = 0
            notifications_sent = 0

            print(f"[MATCHER] Starting evaluation of {len(candidates)} candidates...\n")

            for idx, candidate in enumerate(candidates, 1):
                try:
                    print(f"[MATCHER] [{idx}/{len(candidates)}] Evaluating: {candidate.name} ({candidate.email})")
                    
                    resume_text = resolve_candidate_resume_text(candidate.id, candidate.resume)
                    if not resume_text:
                        print(f"[MATCHER] [{idx}/{len(candidates)}] No resume text - skipping")
                        matches.append({
                            "candidate_id": str(candidate.id),
                            "candidate_name": candidate.name,
                            "candidate_email": candidate.email,
                            "match_score": 0.0,
                            "recommendation": "POOR_FIT",
                            "matched_skills": [],
                            "missing_skills": [],
                            "notification_sent": False,
                            "error": "No resume text available",
                        })
                        continue

                    evaluation = await matcher_agent.evaluate_match(
                        candidate_id=candidate.id,
                        job_id=job_id,
                        candidate_resume=resume_text,
                        job_description=job.description,
                        job_rubric=job.rubric or {},
                        job_title=job.title,
                    )

                    score = evaluation.get("match_score", 0)
                    print(f"[MATCHER] [{idx}/{len(candidates)}] Score: {score:.1f} - {evaluation.get('recommendation', 'POOR_FIT')}")

                    should_notify = evaluation.get("should_notify", False)
                    notification_sent = False

                    print(f"[MATCHER] [{idx}/{len(candidates)}] should_notify={should_notify}, fcm_token={'EXISTS' if candidate.fcm_token else 'MISSING'}")

                    if should_notify and candidate.fcm_token:
                        print(f"[MATCHER] [{idx}/{len(candidates)}] Sending notification...")
                        await send_notification_to_candidate(
                            candidate_id=candidate.id,
                            candidate_name=candidate.name,
                            candidate_email=candidate.email,
                            fcm_token=candidate.fcm_token,
                            job_id=job_id,
                            job_title=job.title,
                            match_score=score,
                            reasoning=evaluation.get("reasoning", ""),
                        )
                        notification_sent = True
                        notifications_sent += 1
                        print(f"[MATCHER] [{idx}/{len(candidates)}] Notification sent ✓")
                    elif should_notify and not candidate.fcm_token:
                        print(f"[MATCHER] [{idx}/{len(candidates)}] ⚠️  Match found but NO FCM token - candidate needs to login to app first")

                    match_result = {
                        "candidate_id": str(candidate.id),
                        "candidate_name": candidate.name,
                        "candidate_email": candidate.email,
                        "match_score": score,
                        "recommendation": evaluation.get("recommendation", "POOR_FIT"),
                        "matched_skills": evaluation.get("matched_skills", []),
                        "missing_skills": evaluation.get("missing_skills", []),
                        "notification_sent": notification_sent,
                    }

                    if should_notify:
                        matched_count += 1

                    matches.append(match_result)

                except Exception as e:
                    print(f"[MATCHER] [{idx}/{len(candidates)}] ERROR: {e}")
                    matches.append({
                        "candidate_id": str(candidate.id),
                        "candidate_name": candidate.name,
                        "candidate_email": candidate.email,
                        "match_score": 0.0,
                        "recommendation": "POOR_FIT",
                        "matched_skills": [],
                        "missing_skills": [],
                        "notification_sent": False,
                        "error": str(e),
                    })

            result = {
                "job_id": str(job_id),
                "job_title": job.title,
                "total_candidates_evaluated": len(candidates),
                "matched_candidates": matched_count,
                "unmatched_candidates": len(candidates) - matched_count,
                "notifications_sent": notifications_sent,
                "matches": matches,
            }

            print(f"\n[MATCHER] SCAN COMPLETED")
            print(f"[MATCHER] Total: {len(candidates)} | Matched: {matched_count} | Notifications: {notifications_sent}")
            print(f"{'='*80}\n")

            return result

        except Exception as e:
            print(f"\n[MATCHER] SCAN FAILED: {e}")
            print(f"{'='*80}\n")
            return {
                "error": str(e),
                "job_id": str(job_id),
                "total_candidates_evaluated": 0,
                "matched_candidates": 0,
                "unmatched_candidates": 0,
                "notifications_sent": 0,
                "matches": [],
            }


_matcher_service: Optional[MatcherService] = None


def get_matcher_service() -> MatcherService:
    """Get or initialize the matcher service."""
    global _matcher_service
    if _matcher_service is None:
        _matcher_service = MatcherService()
    return _matcher_service
