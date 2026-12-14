"""Notifications service for sending messages to candidates."""

import uuid
import logging
from typing import Optional

from services.firebase_config import send_fcm_notification


logger = logging.getLogger(__name__)


async def send_notification_to_candidate(
    candidate_id: uuid.UUID,
    candidate_name: str,
    candidate_email: str,
    fcm_token: str,
    job_id: uuid.UUID,
    job_title: str,
    match_score: float,
    reasoning: str,
) -> bool:
    """Send job match notification to candidate.
    
    Args:
        candidate_id: Candidate's UUID.
        candidate_name: Candidate's name.
        candidate_email: Candidate's email.
        fcm_token: Firebase Cloud Messaging token.
        job_id: Job's UUID.
        job_title: Job title.
        match_score: Match score (0-100).
        reasoning: Explanation of match.
    
    Returns:
        bool: True if notification sent successfully, False otherwise.
    """
    try:
        if not fcm_token:
            print(f"[NOTIFICATION] No FCM token for {candidate_name}")
            return False
        
        # Prepare notification content
        title = f"🎯 Job Match: {job_title}"
        body = f"You matched {match_score:.0f}% with this position!"
        
        data = {
            "type": "job_match",
            "job_id": str(job_id),
            "candidate_id": str(candidate_id),
            "match_score": str(match_score),
        }
        
        print(f"[NOTIFICATION] Sending to {candidate_name} ({candidate_email})")
        print(f"[NOTIFICATION] Job: {job_title} - Score: {match_score:.1f}%")
        print(f"[NOTIFICATION] Title: {title}")
        print(f"[NOTIFICATION] Body: {body}")
        
        # Send via Firebase
        success = await send_fcm_notification(
            fcm_token=fcm_token,
            title=title,
            body=body,
            data=data,
        )
        
        if success:
            print(f"[NOTIFICATION] ✓ Sent successfully to {candidate_name}")
        else:
            print(f"[NOTIFICATION] ✗ Failed to send to {candidate_name}")
        
        return success
        
    except Exception as e:
        logger.error(f"Error sending notification: {e}")
        print(f"[NOTIFICATION] Error: {e}")
        return False


async def send_interview_notification(
    candidate_id: uuid.UUID,
    candidate_name: str,
    candidate_email: str,
    fcm_token: str,
    interview_id: uuid.UUID,
    job_title: str,
    message: str,
) -> bool:
    """Send interview-related notification to candidate.
    
    Args:
        candidate_id: Candidate's UUID.
        candidate_name: Candidate's name.
        candidate_email: Candidate's email.
        fcm_token: Firebase Cloud Messaging token.
        interview_id: Interview's UUID.
        job_title: Job title.
        message: Interview message/details.
    
    Returns:
        bool: True if notification sent successfully, False otherwise.
    """
    try:
        if not fcm_token:
            print(f"[INTERVIEW_NOTIFICATION] No FCM token for {candidate_name}")
            return False
        
        title = f"📋 Interview: {job_title}"
        body = message
        
        data = {
            "type": "interview_notification",
            "interview_id": str(interview_id),
            "candidate_id": str(candidate_id),
        }
        
        print(f"[INTERVIEW_NOTIFICATION] Sending to {candidate_name}")
        print(f"[INTERVIEW_NOTIFICATION] Title: {title}")
        print(f"[INTERVIEW_NOTIFICATION] Message: {message}")
        
        # Send via Firebase
        success = await send_fcm_notification(
            fcm_token=fcm_token,
            title=title,
            body=body,
            data=data,
        )
        
        if success:
            print(f"[INTERVIEW_NOTIFICATION] ✓ Sent successfully")
        else:
            print(f"[INTERVIEW_NOTIFICATION] ✗ Failed to send")
        
        return success
        
    except Exception as e:
        logger.error(f"Error sending interview notification: {e}")
        print(f"[INTERVIEW_NOTIFICATION] Error: {e}")
        return False
