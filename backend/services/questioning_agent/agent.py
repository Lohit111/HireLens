"""HireLens questioning agent."""

import uuid
from typing import Any, Optional

from langchain_core.language_models import BaseChatModel

from .runner import QuestioningGraphRunner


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


_questioning_agent: Optional[QuestioningAgent] = None


def get_questioning_agent() -> QuestioningAgent:
    """Get or initialize the Questioning Agent."""
    global _questioning_agent
    if _questioning_agent is None:
        _questioning_agent = QuestioningAgent()
    return _questioning_agent
