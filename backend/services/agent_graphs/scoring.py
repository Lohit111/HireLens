"""LangGraph workflow for the Scoring Agent."""

from __future__ import annotations

import logging
from typing import Any, Optional, TypedDict
import uuid

from langchain_core.language_models import BaseChatModel
from langchain_core.messages import HumanMessage, SystemMessage
from langgraph.graph import END, START, StateGraph
from pydantic import BaseModel, Field

from services.agent_graphs.llm import get_gemini_chat_model

logger = logging.getLogger(__name__)

MAX_VALIDATION_RETRIES = 2


class CriterionScore(BaseModel):
    """Score and brief evidence for a single rubric criterion."""

    name: str = Field(description="Exact criterion name from the job rubric.")
    score: float = Field(description="Numeric score between 0 and the criterion's max_score.")
    rationale: str = Field(
        description="Brief evidence-based reason citing specific candidate answers."
    )


class ScoringLLMOutput(BaseModel):
    """Structured qualitative and per-criterion output from the LLM."""

    criterion_scores: list[CriterionScore] = Field(
        description="One entry for every criterion in the job rubric."
    )
    feedback: str = Field(
        description="Constructive, actionable feedback addressed to the candidate."
    )
    summary: str = Field(
        description="Concise employer-facing summary of interview performance."
    )
    strengths: list[str] = Field(
        default_factory=list,
        description="Specific technical or communication strengths demonstrated.",
    )
    weaknesses: list[str] = Field(
        default_factory=list,
        description="Specific knowledge gaps or areas needing improvement.",
    )


class NormalizedCriterion(TypedDict):
    """Normalized rubric criterion used for deterministic scoring."""

    name: str
    raw_weight: float
    normalized_weight: float
    max_score: float


class ScoringState(TypedDict):
    """State passed through the Scoring Agent LangGraph workflow."""

    interview_id: str
    job_id: str
    job_title: str
    job_description: str
    required_topics: list[str]
    candidate_resume: str
    criteria: list[dict[str, Any]]
    conversation: list[dict[str, Any]]

    # Derived fields
    is_empty: bool
    normalized_criteria: list[NormalizedCriterion]
    formatted_conversation: str

    # LLM & validation fields
    llm_output: Optional[dict[str, Any]]
    evaluation_output: Optional[dict[str, Any]]
    validation_error: Optional[str]
    retry_count: int


def _normalize_criteria(raw_criteria: list[dict[str, Any]]) -> list[NormalizedCriterion]:
    """Normalize rubric criteria so weights sum to 1.0 and max_score is positive."""
    cleaned: list[dict[str, Any]] = []
    for item in raw_criteria or []:
        name = str(item.get("name", "")).strip()
        if not name:
            continue
        raw_weight = float(item.get("weight", 0.0) or 0.0)
        if raw_weight < 0:
            raw_weight = 0.0
        max_score = float(item.get("max_score", 100.0) or 100.0)
        if max_score <= 0:
            max_score = 100.0
        cleaned.append(
            {
                "name": name,
                "raw_weight": raw_weight,
                "max_score": max_score,
            }
        )

    if not cleaned:
        cleaned = [{"name": "Overall Performance", "raw_weight": 1.0, "max_score": 100.0}]

    total_weight = sum(c["raw_weight"] for c in cleaned)
    equal_weight = 1.0 / len(cleaned)

    result: list[NormalizedCriterion] = []
    for c in cleaned:
        norm_weight = (c["raw_weight"] / total_weight) if total_weight > 0 else equal_weight
        result.append(
            {
                "name": c["name"],
                "raw_weight": c["raw_weight"],
                "normalized_weight": norm_weight,
                "max_score": c["max_score"],
            }
        )
    return result


def _format_completed_conversation(conversation: list[dict[str, Any]]) -> str:
    """Format completed Q&A turns with topic, difficulty, and interviewer intent context."""
    blocks: list[str] = []
    for turn in conversation:
        q_num = turn.get("question_number", "?")
        topic = turn.get("topic", "general")
        difficulty = turn.get("difficulty", "medium")
        question = turn.get("question", "")
        reasoning = turn.get("reasoning")
        feedback = turn.get("feedback")
        answer = turn.get("answer")
        answer_str = answer if answer is not None else "[No answer provided]"

        lines = [f"Question {q_num} [Topic: {topic} | Difficulty: {difficulty}]:"]
        if reasoning:
            lines.append(f"Interviewer Intent: {reasoning}")
        if feedback:
            lines.append(f"Guidance Given Before Question: {feedback}")
        lines.append(f"Question Text: {question}")
        lines.append(f"Candidate Answer:\n{answer_str}")
        blocks.append("\n".join(lines))
    return "\n\n".join(blocks)


def _format_rubric(criteria: list[NormalizedCriterion]) -> str:
    """Format rubric criteria clearly for the scoring prompt."""
    lines = []
    for c in criteria:
        lines.append(
            f"- {c['name']}: max_score={c['max_score']}, "
            f"weight={c['normalized_weight'] * 100:.1f}%"
        )
    return "\n".join(lines)


class ScoringGraphRunner:
    """LangGraph-powered interview scoring agent."""

    def __init__(self, llm: Optional[BaseChatModel] = None) -> None:
        self._llm = llm
        self._graph = self._build_graph()

    def _get_llm(self) -> BaseChatModel:
        if self._llm is None:
            self._llm = get_gemini_chat_model(temperature=0.2)
        return self._llm

    def _build_graph(self):
        builder = StateGraph(ScoringState)

        builder.add_node("prepare_rubric", self._prepare_rubric)
        builder.add_node("evaluate_interview", self._evaluate_interview)
        builder.add_node("compute_and_validate", self._compute_and_validate)

        builder.add_edge(START, "prepare_rubric")
        builder.add_conditional_edges(
            "prepare_rubric",
            self._route_after_prepare,
            {
                "empty": END,
                "evaluate": "evaluate_interview",
            },
        )
        builder.add_edge("evaluate_interview", "compute_and_validate")
        builder.add_conditional_edges(
            "compute_and_validate",
            self._route_after_validate,
            {
                "retry": "evaluate_interview",
                "done": END,
            },
        )

        return builder.compile()

    async def _prepare_rubric(self, state: ScoringState) -> dict[str, Any]:
        conversation = state.get("conversation") or []
        if not conversation:
            return {
                "is_empty": True,
                "evaluation_output": None,
            }

        normalized = _normalize_criteria(state.get("criteria") or [])
        formatted_conv = _format_completed_conversation(conversation)

        return {
            "is_empty": False,
            "normalized_criteria": normalized,
            "formatted_conversation": formatted_conv,
            "validation_error": None,
            "retry_count": 0,
        }

    def _route_after_prepare(self, state: ScoringState) -> str:
        if state.get("is_empty"):
            return "empty"
        return "evaluate"

    async def _evaluate_interview(self, state: ScoringState) -> dict[str, Any]:
        llm = self._get_llm()
        structured_llm = llm.with_structured_output(ScoringLLMOutput)

        rubric_text = _format_rubric(state["normalized_criteria"])
        expected_names = [c["name"] for c in state["normalized_criteria"]]

        retry_note = ""
        if state.get("validation_error"):
            retry_note = (
                f"\n\nCORRECTION REQUIRED (previous response failed validation): "
                f"{state['validation_error']}"
            )

        system_prompt = (
            "You are an objective, thorough senior hiring panelist evaluating a completed "
            "technical screening interview.\n"
            "Instructions:\n"
            "1. Score EVERY criterion in the rubric strictly between 0 and its max_score.\n"
            "2. Use exact criterion names from the rubric: "
            f"{expected_names}.\n"
            "3. Account for question difficulty (easy/medium/hard) and depth/accuracy of "
            "the candidate's actual answers. Do not invent skills not shown in answers.\n"
            "4. Provide concrete, evidence-based strengths, weaknesses, an employer-facing "
            "summary, and constructive candidate-facing feedback."
            f"{retry_note}"
        )

        context_parts: list[str] = []
        if state.get("job_title"):
            context_parts.append(f"Job Title: {state['job_title']}")
        if state.get("job_description"):
            context_parts.append(f"Job Description:\n{state['job_description']}")
        if state.get("required_topics"):
            context_parts.append(f"Required Topics: {', '.join(state['required_topics'])}")
        if state.get("candidate_resume"):
            context_parts.append(f"Candidate Resume:\n{state['candidate_resume']}")

        context_block = ("\n\n".join(context_parts) + "\n\n") if context_parts else ""
        human_prompt = (
            f"{context_block}"
            f"Evaluation Rubric:\n{rubric_text}\n\n"
            f"Completed Interview Transcript:\n{state['formatted_conversation']}"
        )

        result = await structured_llm.ainvoke(
            [SystemMessage(content=system_prompt), HumanMessage(content=human_prompt)]
        )
        validated_result = ScoringLLMOutput.model_validate(result)

        return {"llm_output": validated_result.model_dump()}

    async def _compute_and_validate(self, state: ScoringState) -> dict[str, Any]:
        raw = state.get("llm_output") or {}
        criteria = state["normalized_criteria"]

        # Map returned criterion scores case-insensitively
        returned_by_lower: dict[str, float] = {}
        for item in raw.get("criterion_scores") or []:
            key = str(item.get("name", "")).strip().lower()
            if key:
                returned_by_lower[key] = float(item.get("score", 0.0) or 0.0)

        missing = [c["name"] for c in criteria if c["name"].lower() not in returned_by_lower]
        if missing and state["retry_count"] < MAX_VALIDATION_RETRIES:
            return {
                "validation_error": f"Missing scores for rubric criteria: {missing}.",
                "retry_count": state["retry_count"] + 1,
            }

        scores: dict[str, float] = {}
        weighted_total = 0.0

        for c in criteria:
            name = c["name"]
            max_score = c["max_score"]
            raw_score = returned_by_lower.get(name.lower(), 0.0)
            clamped = max(0.0, min(max_score, raw_score))
            scores[name] = round(clamped, 2)
            weighted_total += (clamped / max_score) * 100.0 * c["normalized_weight"]

        weighted_total = round(max(0.0, min(100.0, weighted_total)), 2)

        strengths = [str(s).strip() for s in (raw.get("strengths") or []) if str(s).strip()]
        weaknesses = [str(w).strip() for w in (raw.get("weaknesses") or []) if str(w).strip()]
        feedback = str(raw.get("feedback") or "").strip() or (
            "Thank you for completing the interview. Review the highlighted gaps to deepen your responses."
        )
        summary = str(raw.get("summary") or "").strip() or (
            f"Candidate achieved a weighted score of {weighted_total}/100 across {len(criteria)} rubric criteria."
        )

        evaluation = {
            "scores": scores,
            "weighted_total": weighted_total,
            "feedback": feedback,
            "summary": summary,
            "strengths": strengths,
            "weaknesses": weaknesses,
        }

        return {
            "evaluation_output": evaluation,
            "validation_error": None,
        }

    def _route_after_validate(self, state: ScoringState) -> str:
        if state.get("validation_error"):
            return "retry"
        return "done"

    async def score_interview(
        self,
        *,
        interview_id: uuid.UUID,
        job_id: uuid.UUID,
        criteria: list[dict[str, Any]],
        conversation: list[dict[str, Any]],
        job_description: str = "",
        job_title: str = "",
        required_topics: Optional[list[str]] = None,
        candidate_resume: str = "",
    ) -> Optional[dict[str, Any]]:
        """Run the LangGraph workflow to score a completed interview."""
        initial_state: ScoringState = {
            "interview_id": str(interview_id),
            "job_id": str(job_id),
            "job_title": job_title,
            "job_description": job_description,
            "required_topics": [t.strip() for t in (required_topics or []) if t and t.strip()],
            "candidate_resume": candidate_resume,
            "criteria": criteria,
            "conversation": conversation,
            "is_empty": False,
            "normalized_criteria": [],
            "formatted_conversation": "",
            "llm_output": None,
            "evaluation_output": None,
            "validation_error": None,
            "retry_count": 0,
        }

        final_state = await self._graph.ainvoke(initial_state)
        if final_state.get("is_empty"):
            return None
        return final_state.get("evaluation_output")

