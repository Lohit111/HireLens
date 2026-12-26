"""Collect structured job listings from external sources."""

import asyncio
import logging
import os
import re
from datetime import datetime, timezone
from time import monotonic
from urllib.parse import urlsplit

import httpx

from agent.agent import JobListing, extract_listings

log = logging.getLogger(__name__)

DEFAULT_ROLES = (
    "software engineer,software developer,backend engineer,frontend engineer,"
    "full stack developer,mobile developer,DevOps engineer,site reliability engineer,"
    "platform engineer,cloud engineer,data engineer,machine learning engineer,"
    "AI engineer,data scientist,QA automation engineer,cybersecurity engineer,"
    "forward deployed engineer,systems engineer,software engineering intern"
)
DEFAULT_LOCATIONS = (
    "Hyderabad,Bengaluru,Mumbai,Chennai,Pune,Delhi NCR,"
    "Gurugram,Noida,Ahmedabad,Kolkata,India"
)
PREFERRED_CITIES = (
    ("hyderabad", "secunderabad"),
    ("bengaluru", "bangalore"),
    ("mumbai", "navi mumbai", "thane"),
    ("chennai",),
    ("pune",),
    ("delhi", "new delhi", "ncr", "gurgaon", "gurugram", "noida", "greater noida", "faridabad", "ghaziabad"),
)
INDIAN_PLACES = (
    "india", "indian", "bharat", "ahmedabad", "gandhinagar", "kolkata",
    "calcutta", "kochi", "cochin", "ernakulam", "thiruvananthapuram", "trivandrum",
    "coimbatore", "mysore", "mysuru", "mangalore", "mangaluru", "visakhapatnam",
    "vizag", "vijayawada", "tirupati", "warangal", "nagpur", "nashik",
    "aurangabad", "indore", "bhopal", "jaipur", "jodhpur", "chandigarh",
    "mohali", "panchkula", "lucknow", "kanpur", "surat", "vadodara",
    "bhubaneswar", "bhubaneshwar", "cuttack", "patna", "ranchi", "guwahati",
    "dehradun", "goa", "panaji", "rajkot", "raipur", "jamshedpur", "madurai",
    "tiruchirappalli", "trichy", "salem", "vellore", "hubli", "hubballi",
    "dharwad", "belagavi", "belgaum", "pondicherry", "puducherry",
    "telangana", "karnataka", "maharashtra", "tamil nadu", "andhra pradesh",
    "kerala", "gujarat", "rajasthan", "uttar pradesh", "west bengal",
    "madhya pradesh", "haryana", "odisha", "orissa", "bihar", "jharkhand",
    "assam", "uttarakhand", "chhattisgarh", "himachal pradesh",
    "jammu and kashmir", "ladakh",
) + tuple(city for group in PREFERRED_CITIES for city in group)

TECH_ROLE = re.compile(
    r"\b(?:software|sde\d*|swe\d*|fde\d*|forward[ -]deployed|"
    r"developer|programmer|coding|full[ -]?stack|front[ -]?end|back[ -]?end|"
    r"web engineer|mobile|android|ios|flutter|react(?: native)?|node\.?js|"
    r"python|java|javascript|typescript|golang|rust|dotnet|asp\.net|"
    r"dev[ -]?ops|devsecops|sre|site reliability|platform engineer|"
    r"infrastructure|cloud|kubernetes|network|systems? (?:engineer|administrator)|"
    r"database|dba|data (?:engineer|scientist|analyst|architect|platform)|"
    r"machine learning|ml engineer|ai|artificial intelligence|genai|llm|nlp|"
    r"computer vision|mlo[ -]?ps|"
    r"qa|sdet|test(?:ing)? (?:engineer|automation)|quality assurance|"
    r"cyber[ -]?security|information security|security engineer|"
    r"application security|penetration test(?:er|ing)|"
    r"embedded|firmware|robotics|automation engineer|"
    r"technical (?:support|architect|consultant|lead|program manager)|tech lead|"
    r"solutions? (?:engineer|architect)|application engineer|"
    r"engineering manager|computer science|it (?:engineer|support|administrator|analyst)|"
    r"erp|sap|salesforce|servicenow|release engineer|build engineer)\b",
    re.I,
)
NON_TECH = re.compile(
    r"\b(?:recruiter|recruitment|talent acquisition|account executive|"
    r"sales representative|business development|marketing manager|product marketing|"
    r"human resources|finance|accountant|copywriter|content writer|"
    r"civil engineer|mechanical engineer|electrical engineer|"
    r"chemical engineer|construction engineer)\b",
    re.I,
)
TECH_DEPT = re.compile(
    r"\b(?:software|engineering|technology|development|infrastructure|"
    r"data science|data engineering|security|information technology|devops)\b",
    re.I,
)
ATS_DOMAINS = [
    "jobs.lever.co", "jobs.eu.lever.co", "jobs.ashbyhq.com",
    "job-boards.greenhouse.io", "boards.greenhouse.io",
    "myworkdayjobs.com", "jobs.smartrecruiters.com",
    "apply.workable.com", "jobs.jobvite.com",
]


def csv_env(name, default=""):
    return list(dict.fromkeys(
        part.strip() for part in os.getenv(name, default).split(",") if part.strip()
    ))


def int_env(name, default, minimum=1, maximum=1000000):
    try:
        raw = int(os.getenv(name, default))
        value = max(minimum, min(maximum, raw))
        if value != raw:
            log.warning("%s outside limits, using %d", name, value)
        return value
    except (ValueError, TypeError):
        log.warning("%s invalid integer, using %d", name, default)
        return default


def enabled(name, default="false"):
    return os.getenv(name, default).strip().lower() == "true"


def text_of(value):
    if isinstance(value, dict):
        return " ".join(text_of(v) for v in value.values())
    if isinstance(value, list):
        return " ".join(text_of(v) for v in value)
    return str(value) if value is not None else ""


def matches_place(value, places):
    return any(re.search(r"(?<![\w])" + re.escape(p) + r"(?![\w])", value, re.I)
               for p in places)


def structured_india(value):
    if isinstance(value, dict):
        return any(
            (key.lower().replace("_", "") in {"country", "countrycode"} and
             text_of(item).strip().lower() in {"in", "ind", "india"})
            or structured_india(item)
            for key, item in value.items()
        )
    if isinstance(value, list):
        return any(structured_india(item) for item in value)
    return False


def india_location(location, country=None):
    # "IN" is only interpreted as a country code in an explicit country field.
    if text_of(country).strip().lower() in {"in", "ind", "india"}:
        return True
    return structured_india(location) or matches_place(text_of(location), INDIAN_PLACES)


def location_priority(location):
    for idx, cities in enumerate(PREFERRED_CITIES):
        if matches_place(text_of(location), cities):
            return idx
    return len(PREFERRED_CITIES)


def technical(title, department=""):
    title = text_of(title)
    if not title or NON_TECH.search(title):
        return False
    if TECH_ROLE.search(title):
        return True
    # Catch generic titles such as "Engineer II" or "Intern" in technical teams.
    return bool(TECH_DEPT.search(text_of(department)) and
                re.search(r"\b(?:engineer|intern|architect|lead|manager|analyst)\b",
                          title, re.I))


def records(payload):
    if isinstance(payload, list):
        return [row for row in payload if isinstance(row, dict)]
    if isinstance(payload, dict) and len(payload) == 1:
        value = next(iter(payload.values()))
        if isinstance(value, list):
            return records(value)
    return [payload] if isinstance(payload, dict) and payload else []


def sort_unique(rows, location, link):
    result = []
    seen = set()
    missing = 0
    for row in sorted(rows, key=lambda x: location_priority(location(x))):
        key = link(row)
        if not key:
            missing += 1
        elif key not in seen:
            seen.add(key)
            result.append(row)
    log.info("Location priority and URL deduplication candidates=%d missing_link=%d duplicates=%d retained=%d",
             len(rows), missing, len(rows) - missing - len(result), len(result))
    return result


async def fetch(url, *, params=None, headers=None, body=None, client=None):
    if client is None:
        async with httpx.AsyncClient(timeout=60) as client:
            return await fetch(url, params=params, headers=headers, body=body, client=client)
    response = await client.request(
        "POST" if body is not None else "GET", url,
        params=params, headers=headers, json=body,
    )
    log.info("HTTP host=%s status=%d", urlsplit(url).hostname, response.status_code)
    response.raise_for_status()
    return response.json()


class ListingAPI:
    interval = 7200
    interval_env = ""

    def __init__(self):
        self.next_run = 0.0
        self.query_index = 0

    def ready(self, configured=True, setting=""):
        """Skip until this source's own polling interval has elapsed."""
        source = type(self).__name__
        if not configured:
            log.info("%s disabled or missing configuration (%s)", source, setting)
            return False
        now = monotonic()
        if now < self.next_run:
            log.info("%s cooldown remaining=%.1fs", source, self.next_run - now)
            return False
        seconds = int_env(self.interval_env, self.interval, minimum=0) if self.interval_env else self.interval
        self.next_run = now + seconds
        log.info("%s polling interval=%ds", source, seconds)
        return True

    def searches(self, count):
        roles = csv_env("JOB_SEARCH_ROLES", DEFAULT_ROLES)
        locations = csv_env("JOB_SEARCH_LOCATIONS", DEFAULT_LOCATIONS)
        # Rotate both dimensions. Insert nationwide searches regularly so jobs
        # outside the preferred cities are also discoverable.
        source = type(self).__name__
        log.info("%s queries=%d roles=%d locations=%d start_index=%d",
                 source, count, len(roles), len(locations), self.query_index)
        if not roles or not locations:
            log.warning("%s empty JOB_SEARCH_ROLES or JOB_SEARCH_LOCATIONS", source)
            return
        cities = [city for city in locations if city.lower() != "india"]
        if "india" in {city.lower() for city in locations} and cities:
            for _ in range(count):
                i = self.query_index
                j = i // 2
                if i % 2 == 0:
                    role = roles[j % len(roles)]
                    city = cities[(j % len(roles) + j // len(roles)) % len(cities)]
                else:
                    role = roles[j % len(roles)]
                    city = "India"
                self.query_index = (i + 1) % (2 * len(roles) * len(cities))
                log.info("%s search role=%r location=%r", source, role, city)
                yield role, city
        else:
            for _ in range(count):
                i = self.query_index
                role = roles[i % len(roles)]
                city = locations[(i % len(roles) + i // len(roles)) % len(locations)]
                self.query_index = (i + 1) % (len(roles) * len(locations))
                log.info("%s search role=%r location=%r", source, role, city)
                yield role, city

    async def run(self) -> list[JobListing] | None:
        """Return ready-to-save listings, or None when polling is skipped."""
        raise NotImplementedError


class GeminiListingAPI(ListingAPI):
    async def run(self) -> list[JobListing] | None:
        rows = await self.fetch_records()
        if rows is None:
            return None
        if not rows:
            return []
        return await extract_listings(rows)

    async def fetch_records(self) -> list[dict] | None:
        raise NotImplementedError


class BoardAPI(GeminiListingAPI):
    boards: str
    default = ""

    def title(self, row):
        return row.get("title") or row.get("text")

    def location(self, row):
        categories = row.get("categories") or {}
        return [
            row.get("location"), row.get("secondaryLocations"), row.get("address"),
            row.get("offices"), categories.get("location"), categories.get("allLocations"),
        ]

    def department(self, row):
        categories = row.get("categories") or {}
        return [row.get("department"), row.get("departments"), row.get("team"),
                categories.get("department"), categories.get("team")]

    def link(self, row):
        return row.get("applyUrl") or row.get("absolute_url") or row.get("jobUrl") or row.get("hostedUrl")

    async def fetch_records(self):
        boards = csv_env(self.boards, self.default)
        if not self.ready(boards, self.boards):
            return None
        listings = []
        async with httpx.AsyncClient(timeout=60) as client:
            for index, board in enumerate(boards, 1):
                if not re.fullmatch(r"[\w.-]+", board) or board in {".", ".."}:
                    log.warning("%s invalid board at position %d", self.boards, index)
                    continue
                log.info("%s board %d/%d %s", type(self).__name__, index, len(boards), board)
                try:
                    payload = await self.jobs(board, client) # type: ignore
                    rows = records(payload.get("jobs", []) if isinstance(payload, dict) else payload)
                    hidden = nontech = outside = missing = kept = 0
                    for row in rows:
                        if row.get("isListed") is False:
                            hidden += 1
                        elif not technical(self.title(row), self.department(row)):
                            nontech += 1
                        elif not india_location(self.location(row), row.get("country")):
                            outside += 1
                        elif not self.link(row):
                            missing += 1
                        else:
                            listings.append({"board": board, "record": row})
                            kept += 1
                    log.info("%s %s raw=%d hidden=%d nontech=%d outside_india=%d missing_link=%d kept=%d",
                             type(self).__name__, board, len(rows), hidden, nontech, outside, missing, kept)
                except (httpx.HTTPError, ValueError, KeyError, TypeError) as exc:
                    log.warning("%s board %s failed (%s)", type(self).__name__, board, type(exc).__name__)
                await asyncio.sleep(0.5)
        result = sort_unique(listings, lambda x: self.location(x["record"]),
                             lambda x: self.link(x["record"]))
        log.info("%s retained %d India technical jobs", type(self).__name__, len(result))
        return result


class GreenhouseAPI(BoardAPI):
    boards = "GREENHOUSE_BOARDS"
    interval_env = "GREENHOUSE_INTERVAL_SECONDS"

    async def jobs(self, board, client=None):
        return await fetch(
            f"https://boards-api.greenhouse.io/v1/boards/{board}/jobs",
            params={"content": "true"}, client=client,
        )


class LeverAPI(BoardAPI):
    boards = "LEVER_BOARDS"
    default = "palantir,spotify"
    interval_env = "LEVER_INTERVAL_SECONDS"

    async def jobs(self, board, client=None):
        return await fetch(
            f"https://api.lever.co/v0/postings/{board}",
            params={"mode": "json"}, client=client,
        )


class AshbyAPI(BoardAPI):
    boards = "ASHBY_BOARDS"
    interval_env = "ASHBY_INTERVAL_SECONDS"

    async def jobs(self, board, client=None):
        return await fetch(
            f"https://api.ashbyhq.com/posting-api/job-board/{board}",
            params={"includeCompensation": "true"}, client=client,
        )


class JobSpyAPI(GeminiListingAPI):
    interval = 3600
    interval_env = "JOBSPY_INTERVAL_SECONDS"

    async def fetch_records(self):
        if not self.ready(enabled("JOBSPY_ENABLED"), "JOBSPY_ENABLED"):
            return None
        from jobspy import scrape_jobs

        result = []
        for role, city in self.searches(int_env("JOBSPY_QUERIES_PER_RUN", 2, maximum=30)):
            try:
                sites = csv_env("JOBSPY_SITES", "indeed,linkedin,naukri")
                if not sites:
                    log.warning("JobSpy empty JOBSPY_SITES")
                    return []
                log.info("JobSpy sites=%r", sites)
                frame = await asyncio.to_thread(
                    scrape_jobs,
                    site_name=sites,
                    search_term=role,
                    google_search_term=f"{role} jobs in {city}, India",
                    location="India" if city.lower() == "india" else f"{city}, India",
                    country_indeed="India",
                    results_wanted=int_env("JOBSPY_RESULTS_WANTED", 30, maximum=500),
                    hours_old=int_env("JOBSPY_HOURS_OLD", 168),
                    linkedin_fetch_description=enabled("JOBSPY_LINKEDIN_DESCRIPTION"),
                )
                rows = frame.astype(object).where(frame.notna(), None).to_dict("records")
                before = len(result)
                result.extend(row for row in rows
                              if technical(row.get("title"))
                              and india_location(row.get("location"), row.get("country")))
                log.info("JobSpy raw=%d kept=%d", len(rows), len(result) - before)
            except Exception as exc:
                log.warning("JobSpy %s / %s failed (%s)", role, city, type(exc).__name__)
            await asyncio.sleep(1)
        return sort_unique(result, lambda x: x.get("location"),
                           lambda x: x.get("job_url_direct") or x.get("job_url"))


class JSearchAPI(GeminiListingAPI):
    interval = 21600
    interval_env = "JSEARCH_INTERVAL_SECONDS"

    async def fetch_records(self):
        key = os.getenv("JSEARCH_API_KEY")
        if not self.ready(key, "JSEARCH_API_KEY"):
            return None
        result = []
        for role, city in self.searches(int_env("JSEARCH_QUERIES_PER_RUN", 1, maximum=20)):
            try:
                data = await fetch(
                    "https://api.openwebninja.com/jsearch/search-v2",
                    headers={"x-api-key": key},
                    params={
                        "query": f"{role} jobs in {city}, India" if city.lower() != "india" else f"{role} jobs in India",
                        "country": "in",
                        "num_pages": int_env("JSEARCH_PAGES", 1, maximum=20),
                        "date_posted": os.getenv("JSEARCH_DATE_POSTED", "week"),
                    },
                )
                values = data.get("data") or {}
                rows = records(values.get("jobs", []) if isinstance(values, dict) else values)
                before = len(result)
                result.extend(row for row in rows if technical(row.get("job_title"))
                              and india_location(jsearch_location(row), row.get("job_country")))
                log.info("JSearch raw=%d kept=%d", len(rows), len(result) - before)
            except (httpx.HTTPError, ValueError, TypeError) as exc:
                log.warning("JSearch %s / %s failed (%s)", role, city, type(exc).__name__)
        return sort_unique(result, jsearch_location, lambda x: x.get("job_apply_link") or x.get("job_google_link"))


def jsearch_location(row):
    return [row.get("job_location"), row.get("job_city"), row.get("job_state"), row.get("job_country")]


def search_query(role=None, city="India"):
    role = role or "software engineering"
    place = "India" if city.lower() == "india" else f"{city}, India"
    return f"{role} jobs in {place} official company careers"


def web_candidate(row):
    """Conservative relevance test for search snippets, not proof of a live job."""
    evidence = " ".join(text_of(row.get(k)) for k in ("title", "content", "support"))
    return bool(TECH_ROLE.search(evidence) and india_location(evidence))


def individual_url(url):
    """Reject obvious generic ATS board homepages and non-HTTP links."""
    if not isinstance(url, str):
        return False
    parts = urlsplit(url)
    if parts.scheme not in {"http", "https"} or not parts.hostname:
        return False
    segments = [x for x in parts.path.split("/") if x]
    host = parts.hostname.lower()
    if host in {"jobs.lever.co", "jobs.eu.lever.co", "jobs.ashbyhq.com"}:
        return len(segments) >= 2
    if host in {"boards.greenhouse.io", "job-boards.greenhouse.io"}:
        return "jobs" in segments and segments[-1] != "jobs"
    return bool(segments)


class TavilyAPI(GeminiListingAPI):
    interval = 7200
    interval_env = "TAVILY_INTERVAL_SECONDS"

    async def fetch_records(self):
        key = os.getenv("TAVILY_API_KEY")
        if not self.ready(key, "TAVILY_API_KEY"):
            return None
        result = []
        for role, city in self.searches(int_env("TAVILY_QUERIES_PER_RUN", 2, maximum=20)):
            try:
                data = await fetch(
                    "https://api.tavily.com/search",
                    headers={"Authorization": f"Bearer {key}"},
                    body={
                        "query": search_query(role, city),
                        "search_depth": "basic",
                        "max_results": 20,
                        "time_range": "week",
                        "include_domains": ATS_DOMAINS,
                    },
                )
                rows = records(data.get("results", []))
                before = len(result)
                result.extend(row for row in rows
                              if individual_url(row.get("url")) and web_candidate(row))
                log.info("Tavily raw=%d kept=%d", len(rows), len(result) - before)
            except (httpx.HTTPError, ValueError, TypeError) as exc:
                log.warning("Tavily %s / %s failed (%s)", role, city, type(exc).__name__)
        return sort_unique(result, lambda x: x.get("content"), lambda x: x.get("url"))


class GeminiSearchAPI(GeminiListingAPI):
    interval = 7200
    interval_env = "GEMINI_SEARCH_INTERVAL_SECONDS"

    async def fetch_records(self):
        key = os.getenv("GOOGLE_API_KEY") or os.getenv("GEMINI_API_KEY")
        if not self.ready(key and enabled("GEMINI_SEARCH_ENABLED"),
                          "GEMINI_SEARCH_ENABLED" if key else "GOOGLE_API_KEY or GEMINI_API_KEY"):
            return None
        model = os.getenv("GEMINI_MODEL", "gemini-2.5-flash")
        result = []
        async with httpx.AsyncClient(timeout=60) as client:
            for role, city in self.searches(int_env("GEMINI_SEARCH_QUERIES_PER_RUN", 1, maximum=10)):
                prompt = f"""
Search for individual, currently open {search_query(role, city)}.
Find up to 20 distinct technical opportunities, including internships and
full-time roles. Include only jobs located in India or explicitly remote
from India. Prefer Hyderabad, Bengaluru, Mumbai, Chennai and Pune.
Prioritize official employer career pages and job-specific ATS URLs.
For each opening provide the exact title, employer, location and supporting
source citation. Exclude generic career pages, expired vacancies, non-technical
roles, training courses and jobs restricted to other countries.
Do not invent job openings or URLs. If no matching results exist, say so.
"""
                try:
                    data = await fetch(
                        f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
                        headers={"x-goog-api-key": key},
                        body={"contents": [{"parts": [{"text": prompt}]}],
                              "tools": [{"google_search": {}}]},
                        client=client,
                    )
                    before = len(result)
                    chunks = redirects_failed = 0
                    for candidate in data.get("candidates", []):
                        metadata = candidate.get("groundingMetadata") or {}
                        supports = {}
                        for item in metadata.get("groundingSupports", []):
                            segment = (item.get("segment") or {}).get("text", "")
                            for index in item.get("groundingChunkIndices", []):
                                supports.setdefault(index, []).append(segment)
                        for index, chunk in enumerate(metadata.get("groundingChunks", [])):
                            chunks += 1
                            web = chunk.get("web") or {}
                            url = web.get("uri", "")
                            if not isinstance(url, str):
                                continue
                            if url.startswith("https://vertexaisearch.cloud.google.com/grounding-api-redirect/"):
                                try:
                                    response = await client.get(url, follow_redirects=False)
                                    if not response.is_redirect:
                                        redirects_failed += 1
                                        continue
                                    url = response.headers.get("location", "")
                                except httpx.HTTPError:
                                    redirects_failed += 1
                                    continue
                            row = {"url": url, "title": web.get("title"),
                                   "support": supports.get(index, [])}
                            if individual_url(url) and web_candidate(row):
                                result.append(row)
                    log.info("Gemini search chunks=%d redirect_failures=%d kept=%d",
                             chunks, redirects_failed, len(result) - before)
                except (httpx.HTTPError, ValueError, TypeError) as exc:
                    log.warning("Gemini search %s / %s failed (%s)", role, city, type(exc).__name__)
        return sort_unique(result, lambda x: x.get("support"), lambda x: x.get("url"))


class GitHubInternshipTracker(ListingAPI):
    URL = (
        "https://raw.githubusercontent.com/"
        "Sarthzk/internship-tracker/main/data/listings.json"
    )
    interval_env = "GITHUB_INTERNSHIP_INTERVAL_SECONDS"

    async def run(self) -> list[JobListing] | None:
        if not self.ready(enabled("GITHUB_INTERNSHIP_ENABLED", "true"), "GITHUB_INTERNSHIP_ENABLED"):
            return None

        async with httpx.AsyncClient(timeout=20) as client:
            data = await fetch(self.URL, client=client)

        listings = []
        for job in records(data):
            link = job.get("url")
            if job.get("status") != "open" or not isinstance(link, str) or not link.strip():
                continue

            posted_on = None
            if job.get("date_posted"):
                try:
                    posted_on = datetime.fromisoformat(job["date_posted"])
                    if posted_on.tzinfo is None:
                        posted_on = posted_on.replace(tzinfo=timezone.utc)
                except (TypeError, ValueError):
                    log.warning("Ignoring invalid internship posting date")

            description = job.get("description") or " - ".join(
                text_of(job[key]) for key in ("title", "company", "locations") if job.get(key)
            )
            # The upsert reserves "source" for the adapter name.
            metadata = dict(job)
            if "source" in metadata:
                metadata["original_source"] = metadata.pop("source")
            listings.append(JobListing(link, posted_on, description, metadata))
        return listings


job_listing_apis = [
    GitHubInternshipTracker(),
    JobSpyAPI(), JSearchAPI(), TavilyAPI(),
    GreenhouseAPI(), LeverAPI(), AshbyAPI(), GeminiSearchAPI(),
]
