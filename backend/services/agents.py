"""AI agents service for interview processing."""

from typing import Any, Optional
import uuid
import json
import logging

from langchain_core.language_models import BaseChatModel
from langchain_core.messages import HumanMessage, SystemMessage

from services.agent_graphs.questioning import QuestioningGraphRunner
from services.agent_graphs.scoring import ScoringGraphRunner

logger = logging.getLogger(__name__)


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

            # Build system prompt for matcher
            system_prompt = """You are an expert recruiter evaluating candidate resume fit for a job position.

Analyze the candidate's resume against the job requirements and provide a structured evaluation.

Return a JSON object with:
{
    "match_score": <0-100 float>,
    "matched_skills": [<list of skills from resume that match job>],
    "missing_skills": [<list of key job skills missing from resume>],
    "recommendation": "<STRONG_FIT|GOOD_FIT|MODERATE_FIT|POOR_FIT>",
    "reasoning": "<explanation of match assessment>",
    "should_notify": <true if match_score >= 70, false otherwise>
}

Be objective and fair in your assessment. Consider both technical and soft skills."""

            # Build evaluation prompt
            evaluation_prompt = f"""Please evaluate this candidate for the job position.

JOB TITLE: {job_title}

JOB DESCRIPTION:
{job_description}

JOB REQUIREMENTS (Rubric):
{json.dumps(job_rubric, indent=2)}

CANDIDATE RESUME:
{candidate_resume}

Provide your evaluation in JSON format."""

            # Get LLM response
            messages = [
                SystemMessage(content=system_prompt),
                HumanMessage(content=evaluation_prompt),
            ]

            print(f"\n[MATCHER] System Prompt:\n{system_prompt}\n")
            print(f"[MATCHER] Evaluation Prompt:\n{evaluation_prompt}\n")
            
            response = await self.llm.ainvoke(messages)
            
            # Handle response content - may be string or list (Gemini returns list of content blocks)
            if isinstance(response.content, list):
                # Extract text from content blocks
                text_parts = []
                for block in response.content:
                    if isinstance(block, dict):
                        if "text" in block:
                            text_parts.append(block["text"])
                    else:
                        text_parts.append(str(block))
                response_text = "".join(text_parts)
            else:
                response_text = response.content
            
            print(f"[MATCHER] LLM Response (raw):\n{response_text}\n")

            # Parse JSON response
            try:
                # Find JSON in response (may be wrapped in markdown code fences)
                json_start = response_text.find("{")
                json_end = response_text.rfind("}") + 1
                if json_start != -1 and json_end > json_start:
                    json_str = response_text[json_start:json_end]
                    print(f"[MATCHER] Extracted JSON:\n{json_str}\n")
                    result = json.loads(json_str)
                else:
                    raise ValueError("No JSON found in response")
            except (json.JSONDecodeError, ValueError) as e:
                logger.warning(f"Failed to parse LLM JSON response: {e}")
                print(f"[MATCHER] Parse error: {e}")
                # Return safe default
                result = {
                    "match_score": 50.0,
                    "matched_skills": [],
                    "missing_skills": [],
                    "recommendation": "MODERATE_FIT",
                    "reasoning": "Could not parse AI response properly",
                    "should_notify": False,
                }

            # Add IDs to result
            result["candidate_id"] = str(candidate_id)
            result["job_id"] = str(job_id)

            return result

        except Exception as e:
            logger.error(f"Matcher agent error: {e}")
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
