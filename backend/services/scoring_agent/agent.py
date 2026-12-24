"""HireLens scoring agent."""

import uuid
from typing import Any, Optional

from langchain_core.language_models import BaseChatModel

from .runner import ScoringGraphRunner


class ScoringAgent:
    """Scoring Agent - Evaluates completed interviews."""

    def __init__(self, llm: Optional[BaseChatModel] = None) -> None:
        self._runner = ScoringGraphRunner(llm=llm)

    async def score_interview(
        self,
        interview_id: uuid.UUID,
        job_id: uuid.UUID,
        criteria: list,
        conversation: list,
        job_description: str = "",
        job_title: str = "",
        required_topics: Optional[list[str]] = None,
        candidate_resume: str = "",
    ) -> Optional[dict[str, Any]]:
        """Score a completed interview.

        Args:
            interview_id: Interview UUID.
            job_id: Job UUID.
            criteria: Evaluation criteria from job rubric.
            conversation: Completed conversation with all answers.
            job_description: Optional job description for role context.
            job_title: Optional job title for seniority/role context.
            required_topics: Optional list of required topics from rubric.
            candidate_resume: Optional extracted candidate resume text.

        Returns:
            dict or None: {
                scores: {[criteria_name]: Float},
                weighted_total: Float (0-100),
                feedback: String,
                summary: String,
                strengths: [String],
                weaknesses: [String]
            }
        """
        return await self._runner.score_interview(
            interview_id=interview_id,
            job_id=job_id,
            criteria=criteria,
            conversation=conversation,
            job_description=job_description,
            job_title=job_title,
            required_topics=required_topics,
            candidate_resume=candidate_resume,
        )


_scoring_agent: Optional[ScoringAgent] = None


def get_scoring_agent() -> ScoringAgent:
    """Get or initialize the Scoring Agent."""
    global _scoring_agent
    if _scoring_agent is None:
        _scoring_agent = ScoringAgent()
    return _scoring_agent
