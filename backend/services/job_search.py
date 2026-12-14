"""Public Lever boards and optional web search. Never request a model-supplied URL."""

import asyncio
import logging
import os
import re
from html import unescape

import httpx

logger = logging.getLogger(__name__)
_POSTING = re.compile(
    r"https://jobs\.lever\.co/([a-zA-Z0-9_-]{1,80})/"
    r"([0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12})(?:/apply)?/?"
)
_API = "https://api.lever.co/v0/postings"


async def search_jobs(client: httpx.AsyncClient, roles: list[str]) -> list[str]:
    """Find posting URLs using short role queries and public employer boards."""
    found = {}
    key = os.getenv("BRAVE_SEARCH_API_KEY")
    if key:
        for role in roles[:2]:
            try:
                response = await client.get(
                    "https://api.search.brave.com/res/v1/web/search",
                    headers={"X-Subscription-Token": key},
                    params={"q": f"site:jobs.lever.co {role}", "count": 6},
                )
                response.raise_for_status()
                for hit in response.json().get("web", {}).get("results", []):
                    url = hit["url"].split("?")[0].split("#")[0]
                    if _POSTING.fullmatch(url):
                        found[url.rstrip("/").removesuffix("/apply")] = None
            except (httpx.HTTPError, ValueError, KeyError):
                logger.warning("Web search failed")
            await asyncio.sleep(1)

    terms = {word for role in roles for word in re.findall(r"\w+", role.lower()) if len(word) > 1}
    ranked = []
    for board in os.getenv("LEVER_BOARDS", "palantir,spotify").split(",")[:5]:
        board = board.strip()
        if not re.fullmatch(r"[\w-]{1,80}", board):
            continue
        try:
            response = await client.get(f"{_API}/{board}", params={"mode": "json", "limit": 100})
            response.raise_for_status()
            for job in response.json():
                score = len(terms.intersection(re.findall(r"\w+", job["text"].lower())))
                if score and _POSTING.fullmatch(job["hostedUrl"]):
                    ranked.append((score, job["hostedUrl"]))
        except (httpx.HTTPError, ValueError, KeyError, TypeError):
            logger.warning("Public board unavailable for %s", board)
    for _, url in sorted(ranked, reverse=True):
        found[url] = None
    return list(found)[:16]


async def fetch_posting(client: httpx.AsyncClient, url: str) -> tuple[str, str] | None:
    """Read the public JSON representation of the job page and verify its apply URL."""
    match = _POSTING.fullmatch(url)
    if not match:
        return None
    board, job_id = match.groups()
    try:
        response = await client.get(f"{_API}/{board}/{job_id}", params={"mode": "json"})
        response.raise_for_status()
        data = response.json()
        apply_url = f"https://jobs.lever.co/{board}/{job_id}/apply"
        if data["applyUrl"].split("?")[0].rstrip("/") == apply_url:
            sections = [data["text"], data["descriptionPlain"][:1600]]
            for section in data.get("lists", []):
                sections.append(unescape(re.sub(r"<[^>]+>", " ", section["content"])))
            return apply_url, "\n".join(sections)[:4500]
    except (httpx.HTTPError, ValueError, KeyError, TypeError):
        logger.warning("Could not verify public posting")
    return None
