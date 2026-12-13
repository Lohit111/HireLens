"""AI agents service for interview processing."""

from typing import Any, Optional
import uuid

from langchain_core.language_models import BaseChatModel

from services.agent_graphs.questioning import QuestioningGraphRunner
from services.agent_graphs.scoring import ScoringGraphRunner


class MatcherAgent:
    """Matcher Agent - Evaluates candidate resume-to-job compatibility."""

    async def evaluate_match(
        self,
        candidate_id: uuid.UUID,
        job_id: uuid.UUID,
        candidate_resume: str,
        job_description: str,
        job_rubric: dict,
    ) -> dict:
        """Evaluate if candidate matches job.

        Args:
            candidate_id: Candidate UUID.
            job_id: Job UUID.
            candidate_resume: Resume text content.
            job_description: Job description text.
            job_rubric: Job evaluation criteria.

        Returns:
            dict: {
                match_score: Float (0-100),
                matched_skills: [String],
                missing_skills: [String],
                recommendation: Enum[STRONG_FIT, GOOD_FIT, MODERATE_FIT, POOR_FIT],
                reasoning: String
            }
        """
        # TODO: Implement LLM call to Matcher Agent
        pass


class QuestioningAgent:
    """Questioning Agent - Generates adaptive interview questions."""

    def __init__(self, llm: Optional[BaseChatModel] = None) -> None:
        self._runner = QuestioningGraphRunner(llm=llm)

    async def generate_next_question(
        self,
        interview_id: uuid.UUID,
        job_id: uuid.UUID,
        job_description: str,
        required_topics: list,
        max_questions: int,
        candidate_resume: str,
        current_conversation: list,
    ) -> Optional[dict[str, Any]]:
        """Generate the next adaptive interview question.

        Args:
            interview_id: Interview UUID.
            job_id: Job UUID.
            job_description: Job description.
            required_topics: List of topics to cover.
            max_questions: Maximum number of questions.
            candidate_resume: Candidate resume text.
            current_conversation: Current Q&A list.

        Returns:
            dict or None: {
                question_number: Int,
                question: String,
                topic: String,
                difficulty: String (easy, medium, hard),
                reasoning: String,
                feedback: Optional[String],
                topics_covered: list[String],
            }, or None if max_questions is reached.
        """
        return await self._runner.generate_next_question(
            interview_id=interview_id,
            job_id=job_id,
            job_description=job_description,
            required_topics=required_topics,
            max_questions=max_questions,
            candidate_resume=candidate_resume,
            current_conversation=current_conversation,
        )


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


# Global agent instances
_matcher_agent: Optional[MatcherAgent] = None
_questioning_agent: Optional[QuestioningAgent] = None
_scoring_agent: Optional[ScoringAgent] = None


def get_matcher_agent() -> MatcherAgent:
    """Get or initialize the Matcher Agent."""
    global _matcher_agent
    if _matcher_agent is None:
        _matcher_agent = MatcherAgent()
    return _matcher_agent


def get_questioning_agent() -> QuestioningAgent:
    """Get or initialize the Questioning Agent."""
    global _questioning_agent
    if _questioning_agent is None:
        _questioning_agent = QuestioningAgent()
    return _questioning_agent


def get_scoring_agent() -> ScoringAgent:
    """Get or initialize the Scoring Agent."""
    global _scoring_agent
    if _scoring_agent is None:
        _scoring_agent = ScoringAgent()
    return _scoring_agent
