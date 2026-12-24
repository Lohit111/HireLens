"""Shared LLM factory for HireLens LangGraph agents."""

import os
from typing import Optional

from dotenv import load_dotenv
from langchain_core.language_models import BaseChatModel
from langchain_google_genai import ChatGoogleGenerativeAI


DEFAULT_GEMINI_MODEL = "gemini-3.5-flash-lite"


def get_gemini_chat_model(
    *,
    model: Optional[str] = None,
    temperature: float = 0.4,
) -> BaseChatModel:
    """Create a configured Gemini chat model instance.

    Reads `GOOGLE_API_KEY` (falling back to `GEMINI_API_KEY`) and `GEMINI_MODEL`
    from environment variables.
    """
    load_dotenv()
    api_key = os.getenv("GOOGLE_API_KEY") or os.getenv("GEMINI_API_KEY")
    if not api_key:
        raise ValueError(
            "GOOGLE_API_KEY (or GEMINI_API_KEY) environment variable is required for Gemini agents."
        )

    resolved_model = model or os.getenv("GEMINI_MODEL") or DEFAULT_GEMINI_MODEL
    return ChatGoogleGenerativeAI(
        model=resolved_model,
        google_api_key=api_key,
        temperature=temperature,
    )

