#!/usr/bin/env python
"""Test script for matcher agent."""

import asyncio
import logging
import json
from uuid import uuid4

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


async def test_matcher_agent():
    """Test the matcher agent with sample data."""

    # Sample data
    candidate_id = uuid4()
    job_id = uuid4()

    sample_resume = """
    JOHN SMITH
    john.smith@email.com | (555) 123-4567
    
    EXPERIENCE:
    - Senior Software Engineer at TechCorp (2020-Present)
      * Led development of microservices architecture
      * Python, Go, Kubernetes, Docker
      * Team lead for 5 engineers
    
    - Software Engineer at StartupXYZ (2018-2020)
      * Full-stack development (Python, JavaScript)
      * REST API design and implementation
      * Database optimization (PostgreSQL)
    
    SKILLS:
    - Languages: Python, JavaScript, Go, SQL
    - Frameworks: FastAPI, React, Django
    - Tools: Docker, Kubernetes, Git
    - Databases: PostgreSQL, MongoDB
    
    EDUCATION:
    - BS Computer Science, State University (2018)
    """

    job_description = """
    Senior Python Engineer

    We're looking for a Senior Python Engineer to join our growing team.
    
    Responsibilities:
    - Design and implement scalable backend services
    - Mentor junior engineers
    - Collaborate with product team on requirements
    - Optimize database queries and API performance
    
    Requirements:
    - 5+ years of Python development experience
    - Experience with microservices and async patterns
    - PostgreSQL expertise
    - Leadership/mentoring experience
    
    Nice to have:
    - Kubernetes experience
    - FastAPI experience
    - Open source contributions
    """

    job_rubric = {
        "required_topics": ["Python", "Microservices", "PostgreSQL", "Leadership"],
        "criteria": [
            {
                "name": "Technical Skills",
                "weight": 0.4,
                "description": "Proficiency in Python and related technologies",
            },
            {
                "name": "Experience Level",
                "weight": 0.3,
                "description": "Years of experience and seniority",
            },
            {
                "name": "Leadership",
                "weight": 0.2,
                "description": "Ability to mentor and lead teams",
            },
            {
                "name": "Culture Fit",
                "weight": 0.1,
                "description": "Alignment with company values",
            },
        ],
    }

    # Test matcher agent
    from services.matcher_agent import get_matcher_agent

    matcher = get_matcher_agent()

    logger.info("Testing MatcherAgent with sample data...")
    logger.info(f"Candidate ID: {candidate_id}")
    logger.info(f"Job ID: {job_id}")

    result = await matcher.evaluate_match(
        candidate_id=candidate_id,
        job_id=job_id,
        candidate_resume=sample_resume,
        job_description=job_description,
        job_rubric=job_rubric,
        job_title="Senior Python Engineer",
    )

    logger.info("\n" + "=" * 60)
    logger.info("MATCHER RESULTS")
    logger.info("=" * 60)
    logger.info(json.dumps(result, indent=2))
    logger.info("=" * 60)

    # Verify required fields
    required_fields = [
        "candidate_id",
        "job_id",
        "match_score",
        "matched_skills",
        "missing_skills",
        "recommendation",
        "reasoning",
        "should_notify",
    ]

    missing_fields = [f for f in required_fields if f not in result]
    if missing_fields:
        logger.error(f"Missing fields in result: {missing_fields}")
        return False

    logger.info(f"\n✓ Match Score: {result['match_score']}/100")
    logger.info(f"✓ Recommendation: {result['recommendation']}")
    logger.info(f"✓ Should Notify: {result['should_notify']}")
    logger.info(f"✓ Matched Skills: {', '.join(result['matched_skills'])}")
    logger.info(f"✓ Missing Skills: {', '.join(result['missing_skills'])}")

    return True


if __name__ == "__main__":
    success = asyncio.run(test_matcher_agent())
    exit(0 if success else 1)
