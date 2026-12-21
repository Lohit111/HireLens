"""AI agents service for interview processing."""

from typing import Any, Optional
import uuid
import logging

from pydantic import BaseModel, Field
from langchain_core.language_models import BaseChatModel
from langchain_core.messages import HumanMessage, SystemMessage

from services.agent_graphs.questioning import QuestioningGraphRunner
from services.agent_graphs.scoring import ScoringGraphRunner

logger = logging.getLogger(__name__)


class MatchOutput(BaseModel):
    """Structured match evaluation output from MatcherAgent."""

    match_score: float = Field(
        description="Match score from 0-100 indicating how well candidate fits job"
    )
    matched_skills: list[str] = Field(
        description="List of skills from candidate resume that match job requirements"
    )
    missing_skills: list[str] = Field(
        description="List of key job skills missing from candidate resume"
    )
    recommendation: str = Field(
        description="Overall recommendation: STRONG_FIT, GOOD_FIT, MODERATE_FIT, or POOR_FIT"
    )
    reasoning: str = Field(
        description="Detailed explanation of match assessment"
    )
    should_notify: bool = Field(
        description="True if match_score >= 70 and candidate should be notified"
    )


class MatcherAgent:
    """Matcher Agent - Evaluates candidate resume-to-job compatibility."""

    def __init__(self, llm: Optional[BaseChatModel] = None) -> None:
        """Initialize matcher agent with LLM.
        
        Args:
            llm: Language model instance. If None, uses default.
        """
        self.llm = llm

    async def evaluate_match(
        self,
        candidate_id: uuid.UUID,
        job_id: uuid.UUID,
        candidate_resume: str,
        job_description: str,
        job_rubric: dict,
        job_title: str = "",
    ) -> dict:
        """Evaluate if candidate matches job.

        Args:
            candidate_id: Candidate UUID.
            job_id: Job UUID.
            candidate_resume: Resume text content.
            job_description: Job description text.
            job_rubric: Job evaluation criteria with required_topics, criteria list.
            job_title: Job title for context.

        Returns:
            dict: {
                candidate_id: UUID,
                job_id: UUID,
                match_score: Float (0-100),
                matched_skills: [String],
                missing_skills: [String],
                recommendation: Enum[STRONG_FIT, GOOD_FIT, MODERATE_FIT, POOR_FIT],
                reasoning: String,
                should_notify: Boolean
            }
        """
        try:
            if not self.llm:
                from services.agent_graphs.llm import get_gemini_chat_model
                self.llm = get_gemini_chat_model()

            # Create structured LLM with Pydantic output schema
            structured_llm = self.llm.with_structured_output(MatchOutput)

            # Build system prompt for matcher
            system_prompt = """You are an expert recruiter evaluating candidate resume fit for a job position.

Analyze the candidate's resume against the job requirements and provide a comprehensive evaluation:

1. Identify skills from the resume that directly match job requirements (matched_skills)
2. Identify key job skills missing from the resume (missing_skills)
3. Calculate match_score: 0-100, considering skill overlap, experience level, and job fit
4. Provide recommendation based on score:
   - 80-100: STRONG_FIT
   - 70-79: GOOD_FIT
   - 50-69: MODERATE_FIT
   - 0-49: POOR_FIT
5. Set should_notify: true if match_score >= 70, false otherwise
6. Provide clear reasoning for your assessment

Be objective and fair. Consider both technical and soft skills."""

            # Build evaluation prompt
            evaluation_prompt = f"""Please evaluate this candidate for the job position.

JOB TITLE: {job_title}

JOB DESCRIPTION:
{job_description}

JOB REQUIREMENTS:
{self._format_rubric(job_rubric)}

CANDIDATE RESUME:
{candidate_resume}

Provide your structured evaluation."""

            messages = [
                SystemMessage(content=system_prompt),
                HumanMessage(content=evaluation_prompt),
            ]

            print(f"\n[MATCHER] System Prompt:\n{system_prompt}\n")
            print(f"[MATCHER] Evaluation Prompt:\n{evaluation_prompt}\n")
            
            # Use structured output - no manual JSON parsing needed
            raw_match_output = await structured_llm.ainvoke(messages)
            match_output = (
                raw_match_output
                if isinstance(raw_match_output, MatchOutput)
                else MatchOutput.model_validate(raw_match_output)
            )
            
            print(f"[MATCHER] LLM Response (structured):")
            print(f"  Match Score: {match_output.match_score}")
            print(f"  Recommendation: {match_output.recommendation}")
            print(f"  Matched Skills: {match_output.matched_skills}")
            print(f"  Missing Skills: {match_output.missing_skills}")
            print(f"  Should Notify: {match_output.should_notify}\n")

            # Convert to dict and add IDs
            result = {
                "candidate_id": str(candidate_id),
                "job_id": str(job_id),
                "match_score": match_output.match_score,
                "matched_skills": match_output.matched_skills,
                "missing_skills": match_output.missing_skills,
                "recommendation": match_output.recommendation,
                "reasoning": match_output.reasoning,
                "should_notify": match_output.should_notify,
            }

            return result

        except Exception as e:
            logger.error(f"Matcher agent error: {e}")
            print(f"[MATCHER] Error: {e}\n")
            return {
                "candidate_id": str(candidate_id),
                "job_id": str(job_id),
                "match_score": 0.0,
                "matched_skills": [],
                "missing_skills": [],
                "recommendation": "POOR_FIT",
                "reasoning": f"Evaluation failed: {str(e)}",
                "should_notify": False,
            }

    @staticmethod
    def _format_rubric(rubric: dict) -> str:
        """Format job rubric for display."""
        if not rubric:
            return "No specific rubric provided"
        
        lines = []
        if "required_topics" in rubric:
            lines.append("Required Topics:")
            for topic in rubric["required_topics"]:
                lines.append(f"  - {topic}")
        
        if "criteria" in rubric:
            lines.append("\nEvaluation Criteria:")
            for criterion in rubric["criteria"]:
                if isinstance(criterion, dict):
                    lines.append(f"  - {criterion.get('name', 'Unnamed')}")
                else:
                    lines.append(f"  - {criterion}")
        
        return "\n".join(lines)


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
