"""File storage service using Supabase."""

import io
import logging
import os
from typing import Optional

from pypdf import PdfReader
from supabase import create_client, Client

logger = logging.getLogger(__name__)


def extract_text_from_pdf(file_data: bytes, max_chars: int = 12000) -> str:
    """Extract plain text from PDF bytes.

    Args:
        file_data: Raw PDF bytes.
        max_chars: Maximum characters to return to keep LLM prompts bounded.

    Returns:
        str: Extracted text, or empty string if extraction fails.
    """
    if not file_data:
        return ""

    try:
        reader = PdfReader(io.BytesIO(file_data))
        pages = [page.extract_text() or "" for page in reader.pages]
        text = "\n".join(part.strip() for part in pages if part and part.strip())
        return text[:max_chars]
    except Exception as exc:
        logger.warning("Failed to extract text from PDF: %s", exc)
        return ""


class StorageService:
    """Supabase storage service for managing resumes and files."""

    def __init__(self):
        """Initialize Supabase client."""
        self.url = os.getenv("SUPABASE_URL")
        self.key = os.getenv("SUPABASE_KEY")
        self.bucket_name = "resumes"

        if not self.url or not self.key:
            raise ValueError("SUPABASE_URL and SUPABASE_KEY environment variables required")

        self.client: Client = create_client(self.url, self.key)

    def upload_resume(self, user_id: str, file_data: bytes) -> str:
        """Upload a resume file to Supabase storage.

        Args:
            user_id: User ID (UUID).
            file_data: File content as bytes.

        Returns:
            str: Full storage path (e.g., "resumes/{user_id}/resume.pdf").

        Raises:
            ValueError: If file is invalid or upload fails.
        """
        path = f"{user_id}/resume.pdf"

        try:
            # Upload to bucket (overwrites if exists)
            response = self.client.storage.from_(self.bucket_name).upload(
                path=path,
                file=file_data,
                file_options={"upsert": True},
            )

            if not response:
                raise ValueError("Upload response is empty")

            return f"{self.bucket_name}/{path}"
        except Exception as e:
            raise ValueError(f"Failed to upload resume: {str(e)}")

    def delete_resume(self, user_id: str) -> bool:
        """Delete a resume file from storage.

        Args:
            user_id: User ID (UUID).

        Returns:
            bool: True if deleted, False if not found.
        """
        path = f"{user_id}/resume.pdf"

        try:
            self.client.storage.from_(self.bucket_name).remove([path])
            return True
        except Exception as e:
            # Return False if file not found, raise for other errors
            if "not found" in str(e).lower():
                return False
            raise ValueError(f"Failed to delete resume: {str(e)}")

    def get_resume_url(self, user_id: str) -> Optional[str]:
        """Get a signed URL for downloading the resume (private bucket).

        Args:
            user_id: User ID (UUID).

        Returns:
            str: Signed download URL, or None if file not found.
        """
        path = f"{user_id}/resume.pdf"

        try:
            response = self.client.storage.from_(self.bucket_name).create_signed_url(
                path=path,
                expires_in=3600,  # 1 hour
            )
            return response.get("signedURL") if response else None
        except Exception as e:
            if "not found" in str(e).lower():
                return None
            raise ValueError(f"Failed to generate resume URL: {str(e)}")

    def download_resume(self, user_id: str) -> Optional[bytes]:
        """Download a candidate's resume PDF bytes from Supabase storage.

        Args:
            user_id: User ID (UUID).

        Returns:
            bytes or None: File bytes if found, otherwise None.
        """
        path = f"{user_id}/resume.pdf"

        try:
            data = self.client.storage.from_(self.bucket_name).download(path)
            return data if data else None
        except Exception as e:
            if "not found" in str(e).lower():
                return None
            raise ValueError(f"Failed to download resume: {str(e)}")

    def get_resume_text(self, user_id: str) -> str:
        """Download and extract plain text from a candidate's PDF resume."""
        data = self.download_resume(user_id)
        if not data:
            return ""
        return extract_text_from_pdf(data)


# Global storage service instance
_storage_service: Optional[StorageService] = None


def get_storage_service() -> StorageService:
    """Get or initialize the storage service.

    Returns:
        StorageService: The storage service instance.
    """
    global _storage_service
    if _storage_service is None:
        _storage_service = StorageService()
    return _storage_service


def resolve_candidate_resume_text(user_id: str, resume_value: Optional[str]) -> str:
    """Resolve candidate resume field into plain text for AI agents.

    If `resume_value` points to a stored PDF path (e.g. `resumes/{id}/resume.pdf`),
    downloads and extracts text from Supabase storage; falls back cleanly if
    storage is not configured or unavailable. If `resume_value` is already plain
    text, returns it directly.
    """
    if not resume_value:
        return ""

    stripped = resume_value.strip()
    is_storage_path = stripped.startswith("resumes/") or stripped.lower().endswith(".pdf")
    if not is_storage_path:
        return stripped

    try:
        return get_storage_service().get_resume_text(user_id)
    except Exception as exc:
        logger.warning("Could not load resume text for user %s: %s", user_id, exc)
        return ""
