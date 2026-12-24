"""Matcher API endpoints."""

import uuid
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy.ext.asyncio import AsyncSession

from models.database import get_db
from services.matcher_agent.runner import get_matcher_service

router = APIRouter(prefix="/api/matcher", tags=["matcher"])


class MatcherResponse(BaseModel):
    """Matcher scan response."""

    job_id: str
    job_title: Optional[str] = None
    total_candidates_evaluated: int
    matched_candidates: int
    unmatched_candidates: int
    notifications_sent: int
    matches: list = []

    class Config:
        from_attributes = True


@router.post("/scan-job/{job_id}", response_model=MatcherResponse)
async def scan_and_match_job(
    job_id: uuid.UUID,
    limit: int = 100,
    offset: int = 0,
    db: AsyncSession = Depends(get_db),
):
    """Scan all candidates and match against a specific job."""
    print(f"\n[API] POST /api/matcher/scan-job/{job_id}")
    
    try:
        print(f"[API] Getting matcher service...")
        matcher_service = get_matcher_service()
        
        print(f"[API] Starting matcher scan...")
        result = await matcher_service.scan_and_match_job(
            db=db,
            job_id=job_id,
            limit=limit,
            offset=offset,
        )

        if "error" in result:
            print(f"[API] Error: {result['error']}\n")
            raise HTTPException(status_code=404, detail=result["error"])

        print(f"[API] Scan complete - Matched: {result['matched_candidates']}, "
              f"Notifications: {result['notifications_sent']}\n")
        
        return MatcherResponse(**result)

    except HTTPException:
        raise
    except Exception as e:
        print(f"[API] Exception: {e}\n")
        raise HTTPException(status_code=500, detail=f"Matching failed: {str(e)}")
