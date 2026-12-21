"""LangGraph workflow for the adaptive Questioning Agent."""

from __future__ import annotations

import logging
from typing import Any, Literal, Optional, TypedDict
import uuid

from langchain_core.language_models import BaseChatModel
from langchain_core.messages import HumanMessage, SystemMessage
from langgraph.graph import END, START, StateGraph
from pydantic import BaseModel, Field

from services.agent_graphs.llm import get_gemini_chat_model

logger = logging.getLogger(__name__)

Difficulty = Literal["easy", "medium", "hard"]
PerformanceLevel = Literal["struggling", "adequate", "strong"]
AnswerQuality = Literal["weak", "moderate", "strong"]

MAX_VALIDATION_RETRIES = 2


class AnswerAssessment(BaseModel):
    """Structured assessment of the candidate's conversation so far."""

    answer_quality: AnswerQuality = Field(
        description="Quality of the candidate's most recent answer."
    )
    performance_level: PerformanceLevel = Field(
        description="Overall candidate performance across the conversation so far."
    )
    topics_addressed_in_answer: list[str] = Field(
        default_factory=list,
        description=(
            "Subset of required_topics the candidate demonstrated or meaningfully "
            "addressed in their previous answers."
        ),
    )
    should_follow_up: bool = Field(
        description=(
            "True to ask a dynamic follow-up anchored in the candidate's last answer; "
            "False to transition to another topic."
        )
    )
    target_topic: str = Field(
        description="Topic from required_topics to focus the next question on."
    )
    target_difficulty: Difficulty = Field(
        description="Recommended difficulty (easy, medium, or hard) for the next question."
    )
    constructive_feedback: str = Field(
        description=(
            "Brief, encouraging constructive feedback (1-2 sentences) acknowledging "
            "what was good in the candidate's last answer and guiding them on what "
            "makes a strong response."
        )
    )
    planning_notes: str = Field(
        description=(
            "Specific detail from the candidate's answer or resume to build the "
            "next dynamic question around."
        )
    )


class QuestionOutput(BaseModel):
    """Structured question returned by the Questioning Agent."""

    question_number: int = Field(description="1-based sequential question number.")
    question: str = Field(
        description=(
            "Conversational question for the candidate. For follow-up turns (Q2+), "
            "begin with brief, natural constructive feedback/guidance before asking "
            "the next question."
        )
    )
    topic: str = Field(description="Selected topic from required_topics.")
    difficulty: Difficulty = Field(description="easy, medium, or hard.")
    reasoning: str = Field(
        description="Concise explanation of why this question, topic, and difficulty fit right now."
    )


class QuestioningState(TypedDict):
    """State passed through the Questioning Agent LangGraph workflow."""

    interview_id: str
    job_id: str
    job_description: str
    required_topics: list[str]
    max_questions: int
    candidate_resume: str
    current_conversation: list[dict[str, Any]]

    # Derived & planning fields
    is_complete: bool
    question_number: int
    topics_covered: list[str]
    remaining_topics: list[str]
    performance_level: PerformanceLevel
    should_follow_up: bool
    target_topic: str
    target_difficulty: Difficulty
    constructive_feedback: str
    planning_notes: str

    # Output & validation fields
    question_output: Optional[dict[str, Any]]
    validation_error: Optional[str]
    retry_count: int


def _normalize_topic(candidate_topic: str, required_topics: list[str]) -> Optional[str]:
    """Match a topic string to the exact casing in `required_topics`."""
    if not required_topics:
        return candidate_topic.strip() or "general"

    cleaned = (candidate_topic or "").strip().lower()
    for topic in required_topics:
        if topic.strip().lower() == cleaned:
            return topic
    return None


def _merge_topics(existing: list[str], additions: list[str], required_topics: list[str]) -> list[str]:
    """Preserve order while adding normalized required topics without duplicates."""
    merged = list(existing)
    seen = {t.lower() for t in merged}
    for raw in additions:
        norm = _normalize_topic(raw, required_topics)
        if norm and norm.lower() not in seen:
            merged.append(norm)
            seen.add(norm.lower())
    return merged


def _format_conversation(conversation: list[dict[str, Any]]) -> str:
    """Format prior Q&A turns cleanly for LLM prompts."""
    if not conversation:
        return "No prior questions or answers yet."

    lines: list[str] = []
    for item in conversation:
        q_num = item.get("question_number", "?")
        topic = item.get("topic", "general")
        difficulty = item.get("difficulty", "easy")
        question = item.get("question", "")
        answer = item.get("answer")
        lines.append(f"Q{q_num} [{topic} | {difficulty}]: {question}")
        lines.append(f"A{q_num}: {answer if answer is not None else '[Pending answer]'}")
    return "\n".join(lines)


class QuestioningGraphRunner:
    """LangGraph-powered adaptive interviewing agent."""

    def __init__(self, llm: Optional[BaseChatModel] = None) -> None:
        self._llm = llm
        self._graph = self._build_graph()

    def _get_llm(self) -> BaseChatModel:
        if self._llm is None:
            self._llm = get_gemini_chat_model(temperature=0.4)
        return self._llm

    def _build_graph(self):
        builder = StateGraph(QuestioningState)

        builder.add_node("prepare_context", self._prepare_context)
        builder.add_node("assess_and_plan", self._assess_and_plan)
        builder.add_node("generate_question", self._generate_question)
        builder.add_node("validate_output", self._validate_output)

        builder.add_edge(START, "prepare_context")
        builder.add_conditional_edges(
            "prepare_context",
            self._route_after_prepare,
            {
                "complete": END,
                "initial": "generate_question",
                "follow_up": "assess_and_plan",
            },
        )
        builder.add_edge("assess_and_plan", "generate_question")
        builder.add_edge("generate_question", "validate_output")
        builder.add_conditional_edges(
            "validate_output",
            self._route_after_validate,
            {
                "retry": "generate_question",
                "done": END,
            },
        )

        return builder.compile()

    async def _prepare_context(self, state: QuestioningState) -> dict[str, Any]:
        conversation = state.get("current_conversation") or []
        required_topics = [t.strip() for t in (state.get("required_topics") or []) if t and t.strip()]
        max_questions = state.get("max_questions") or 0

        if max_questions <= 0 or len(conversation) >= max_questions:
            return {
                "is_complete": True,
                "required_topics": required_topics,
                "question_output": None,
            }

        topics_covered: list[str] = []
        for turn in conversation:
            norm = _normalize_topic(str(turn.get("topic", "")), required_topics)
            if norm:
                topics_covered = _merge_topics(topics_covered, [norm], required_topics)

        covered_lower = {t.lower() for t in topics_covered}
        remaining_topics = [t for t in required_topics if t.lower() not in covered_lower]

        initial_topic = (
            remaining_topics[0]
            if remaining_topics
            else (required_topics[0] if required_topics else "general")
        )

        return {
            "is_complete": False,
            "required_topics": required_topics,
            "question_number": len(conversation) + 1,
            "topics_covered": topics_covered,
            "remaining_topics": remaining_topics,
            "performance_level": "adequate",
            "should_follow_up": False,
            "target_topic": initial_topic,
            "target_difficulty": "easy",
            "constructive_feedback": "",
            "planning_notes": (
                "First question: keep it warm, introductory, and anchored in the "
                "candidate's resume and role background without deep-diving yet."
            ),
            "validation_error": None,
            "retry_count": 0,
        }

    def _route_after_prepare(self, state: QuestioningState) -> str:
        if state.get("is_complete"):
            return "complete"
        if not state.get("current_conversation"):
            return "initial"
        return "follow_up"

    async def _assess_and_plan(self, state: QuestioningState) -> dict[str, Any]:
        llm = self._get_llm()
        structured_llm = llm.with_structured_output(AnswerAssessment)

        required_topics = state["required_topics"]
        topics_str = ", ".join(required_topics) if required_topics else "general"
        covered_str = ", ".join(state["topics_covered"]) or "none yet"
        remaining_str = ", ".join(state["remaining_topics"]) or "none remaining"
        questions_left = state["max_questions"] - len(state["current_conversation"])

        system_prompt = (
            "You are a thoughtful, constructive senior technical interviewer planning the "
            "next turn of an adaptive interview.\n"
            "Analyze the candidate's actual answers rather than using a fixed script:\n"
            "1. Evaluate the quality of the most recent answer and overall performance.\n"
            "2. Mark any required_topics the candidate naturally addressed in their answers.\n"
            "3. Decide whether to ask a dynamic follow-up on what they just said (e.g., to "
            "clarify a gap, explore a decision/project they mentioned, or probe deeper) OR "
            "transition to an uncovered required topic.\n"
            "4. Treat uncovered topics as a soft priority guide (not rigidly compulsory) "
            "when transitioning, especially as remaining question slots tighten.\n"
            "5. Adjust difficulty: ramp up (easy -> medium -> hard) after strong answers; "
            "keep easy/medium and offer supportive framing after weak or vague answers.\n"
            "6. Write brief, encouraging constructive feedback that acknowledges what was "
            "good and gently guides the candidate on what a strong answer covers.\n"
            f"Valid required_topics: [{topics_str}]."
        )

        human_prompt = (
            f"Job Description:\n{state['job_description']}\n\n"
            f"Candidate Resume:\n{state['candidate_resume'] or 'No resume text provided.'}\n\n"
            f"Topics marked covered so far: {covered_str}\n"
            f"Remaining uncovered topics: {remaining_str}\n"
            f"Questions remaining (including this one): {questions_left}\n\n"
            f"Conversation So Far:\n{_format_conversation(state['current_conversation'])}"
        )

        assessment = AnswerAssessment.model_validate(
            await structured_llm.ainvoke(
                [SystemMessage(content=system_prompt), HumanMessage(content=human_prompt)]
            )
        )

        updated_covered = _merge_topics(
            state["topics_covered"],
            assessment.topics_addressed_in_answer,
            required_topics,
        )
        covered_lower = {t.lower() for t in updated_covered}
        updated_remaining = [t for t in required_topics if t.lower() not in covered_lower]

        chosen_topic = _normalize_topic(assessment.target_topic, required_topics)
        if chosen_topic is None:
            chosen_topic = (
                updated_remaining[0]
                if updated_remaining
                else (required_topics[0] if required_topics else "general")
            )

        return {
            "topics_covered": updated_covered,
            "remaining_topics": updated_remaining,
            "performance_level": assessment.performance_level,
            "should_follow_up": assessment.should_follow_up,
            "target_topic": chosen_topic,
            "target_difficulty": assessment.target_difficulty,
            "constructive_feedback": assessment.constructive_feedback.strip(),
            "planning_notes": assessment.planning_notes.strip(),
        }

    async def _generate_question(self, state: QuestioningState) -> dict[str, Any]:
        llm = self._get_llm()
        structured_llm = llm.with_structured_output(QuestionOutput)

        is_first_question = len(state["current_conversation"]) == 0
        required_topics = state["required_topics"]
        topics_str = ", ".join(required_topics) if required_topics else "general"

        if is_first_question:
            turn_instructions = (
                "This is Question 1 (the opening of the interview).\n"
                "- Keep it warm, welcoming, and introductory at 'easy' difficulty.\n"
                "- Do NOT deep-dive into hard technical trivia or edge cases yet.\n"
                "- Reference relevant background or projects from the candidate's resume "
                "(or the role context if no resume is available) and invite them to walk "
                "through their experience related to the target topic."
            )
        else:
            turn_instructions = (
                f"This is Question {state['question_number']} of {state['max_questions']}.\n"
                f"- Follow-up mode: {'Dynamic follow-up on previous answer' if state['should_follow_up'] else 'Smooth transition to target topic'}.\n"
                f"- Candidate performance level: {state['performance_level']}.\n"
                f"- Constructive feedback to weave in: {state['constructive_feedback']}\n"
                f"- Planning focus: {state['planning_notes']}\n"
                "- Start your `question` text with 1-2 brief, natural sentences of "
                "constructive feedback/guidance based on what the candidate just answered, "
                "then ask a tailored, non-generic question directly connected to their "
                "answer and/or resume. Never repeat an earlier question."
            )

        retry_note = ""
        if state.get("validation_error"):
            retry_note = (
                f"\n\nIMPORTANT CORRECTION NEEDED (previous attempt failed validation): "
                f"{state['validation_error']}"
            )

        system_prompt = (
            "You are an expert, empathetic technical interviewer conducting an adaptive "
            "screening interview.\n"
            f"{turn_instructions}\n\n"
            "Constraints:\n"
            f"- `question_number` MUST be {state['question_number']}.\n"
            f"- `topic` MUST be one of: [{topics_str}] (prefer `{state['target_topic']}`).\n"
            f"- `difficulty` MUST be `{state['target_difficulty']}` (easy, medium, or hard).\n"
            "- `reasoning` must concisely explain why this question, topic, and difficulty "
            "make sense at this point in the interview."
            f"{retry_note}"
        )

        human_prompt = (
            f"Job Description:\n{state['job_description']}\n\n"
            f"Candidate Resume:\n{state['candidate_resume'] or 'No resume text provided.'}\n\n"
            f"Topics Covered So Far: {', '.join(state['topics_covered']) or 'None'}\n"
            f"Remaining Topics: {', '.join(state['remaining_topics']) or 'None'}\n\n"
            f"Conversation So Far:\n{_format_conversation(state['current_conversation'])}"
        )

        result = QuestionOutput.model_validate(
            await structured_llm.ainvoke(
                [SystemMessage(content=system_prompt), HumanMessage(content=human_prompt)]
            )
        )

        return {
            "question_output": result.model_dump(),
        }

    async def _validate_output(self, state: QuestioningState) -> dict[str, Any]:
        raw = dict(state.get("question_output") or {})
        required_topics = state["required_topics"]
        expected_q_num = state["question_number"]

        # Enforce exact sequential question_number
        raw["question_number"] = expected_q_num

        # Force introductory Q1 difficulty to easy
        if expected_q_num == 1:
            raw["difficulty"] = "easy"

        errors: list[str] = []

        question_text = str(raw.get("question") or "").strip()
        if not question_text:
            errors.append("`question` must not be empty.")

        # Check duplicate against prior questions
        prior_questions = {
            str(item.get("question", "")).strip().lower()
            for item in state["current_conversation"]
        }
        if question_text.lower() in prior_questions:
            errors.append("Generated question duplicates a previous question.")

        # Validate & normalize topic against required_topics
        norm_topic = _normalize_topic(str(raw.get("topic") or ""), required_topics)
        if norm_topic is None:
            if state["retry_count"] < MAX_VALIDATION_RETRIES and required_topics:
                errors.append(
                    f"`topic` '{raw.get('topic')}' must be one of {required_topics}."
                )
            else:
                norm_topic = state["target_topic"]
        if norm_topic:
            raw["topic"] = norm_topic

        # Validate difficulty
        difficulty = str(raw.get("difficulty") or "").strip().lower()
        if difficulty not in {"easy", "medium", "hard"}:
            raw["difficulty"] = state["target_difficulty"]
        else:
            raw["difficulty"] = difficulty

        if not str(raw.get("reasoning") or "").strip():
            raw["reasoning"] = (
                f"Selected {raw['topic']} at {raw['difficulty']} difficulty based on "
                "candidate background and conversation progress."
            )

        if errors and state["retry_count"] < MAX_VALIDATION_RETRIES:
            return {
                "validation_error": " ".join(errors),
                "retry_count": state["retry_count"] + 1,
            }

        updated_covered = _merge_topics(
            state["topics_covered"],
            [raw["topic"]],
            required_topics,
        )
        covered_lower = {t.lower() for t in updated_covered}
        updated_remaining = [t for t in required_topics if t.lower() not in covered_lower]

        raw["feedback"] = state.get("constructive_feedback") or None
        raw["topics_covered"] = updated_covered

        return {
            "question_output": raw,
            "topics_covered": updated_covered,
            "remaining_topics": updated_remaining,
            "validation_error": None,
        }

    def _route_after_validate(self, state: QuestioningState) -> str:
        if state.get("validation_error"):
            return "retry"
        return "done"

    async def generate_next_question(
        self,
        *,
        interview_id: uuid.UUID,
        job_id: uuid.UUID,
        job_description: str,
        required_topics: list[str],
        max_questions: int,
        candidate_resume: str,
        current_conversation: list[dict[str, Any]],
    ) -> Optional[dict[str, Any]]:
        """Run the LangGraph workflow to generate the next adaptive question."""
        initial_state: QuestioningState = {
            "interview_id": str(interview_id),
            "job_id": str(job_id),
            "job_description": job_description,
            "required_topics": required_topics,
            "max_questions": max_questions,
            "candidate_resume": candidate_resume,
            "current_conversation": current_conversation,
            "is_complete": False,
            "question_number": len(current_conversation) + 1,
            "topics_covered": [],
            "remaining_topics": [],
            "performance_level": "adequate",
            "should_follow_up": False,
            "target_topic": "",
            "target_difficulty": "easy",
            "constructive_feedback": "",
            "planning_notes": "",
            "question_output": None,
            "validation_error": None,
            "retry_count": 0,
        }

        final_state = await self._graph.ainvoke(initial_state)
        if final_state.get("is_complete"):
            return None
        return final_state.get("question_output")

