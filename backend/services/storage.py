"""File storage service using local filesystem."""

import io
import logging
import os
from typing import Optional

from pypdf import PdfReader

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
    """Local filesystem storage service for managing resumes."""

    def __init__(self):
        """Initialize local storage directory."""
        # Create storage directory in backend root
        self.base_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        self.storage_dir = os.path.join(self.base_dir, "storage", "resumes")
        os.makedirs(self.storage_dir, exist_ok=True)
        logger.info(f"Local storage directory: {self.storage_dir}")

    def upload_resume(self, user_id: str, file_data: bytes) -> str:
        """Upload a resume file to local storage.

        Args:
            user_id: User ID (UUID).
            file_data: File content as bytes.

        Returns:
            str: Storage path (e.g., "resumes/{user_id}/resume.pdf").

        Raises:
            ValueError: If upload fails.
        """
        try:
            user_dir = os.path.join(self.storage_dir, str(user_id))
            os.makedirs(user_dir, exist_ok=True)
            
            file_path = os.path.join(user_dir, "resume.pdf")
            with open(file_path, "wb") as f:
                f.write(file_data)
            
            logger.info(f"Resume uploaded for user {user_id}: {file_path}")
            return f"resumes/{user_id}/resume.pdf"
        except Exception as e:
            logger.error(f"Failed to upload resume: {str(e)}")
            raise ValueError(f"Failed to upload resume: {str(e)}")

    def delete_resume(self, user_id: str) -> bool:
        """Delete a resume file from storage.

        Args:
            user_id: User ID (UUID).

        Returns:
            bool: True if deleted, False if not found.
        """
        try:
            file_path = os.path.join(self.storage_dir, str(user_id), "resume.pdf")
            if os.path.exists(file_path):
                os.remove(file_path)
                logger.info(f"Resume deleted for user {user_id}")
                return True
            logger.warning(f"Resume not found for user {user_id}")
            return False
        except Exception as e:
            logger.error(f"Failed to delete resume: {str(e)}")
            raise ValueError(f"Failed to delete resume: {str(e)}")

    def get_resume_path(self, user_id: str) -> Optional[str]:
        """Get the filesystem path for a resume.

        Args:
            user_id: User ID (UUID).

        Returns:
            str: Absolute file path, or None if file not found.
        """
        file_path = os.path.join(self.storage_dir, str(user_id), "resume.pdf")
        if os.path.exists(file_path):
            return file_path
        return None

    def download_resume(self, user_id: str) -> Optional[bytes]:
        """Download a candidate's resume PDF bytes from local storage.

        Args:
            user_id: User ID (UUID).

        Returns:
            bytes or None: File bytes if found, otherwise None.
        """
        try:
            file_path = os.path.join(self.storage_dir, str(user_id), "resume.pdf")
            if os.path.exists(file_path):
                with open(file_path, "rb") as f:
                    return f.read()
            logger.warning(f"Resume file not found: {file_path}")
            return None
        except Exception as e:
            logger.error(f"Failed to download resume: {str(e)}")
            raise ValueError(f"Failed to download resume: {str(e)}")

    def get_resume_text(self, user_id: str) -> str:
        """Download and extract plain text from a candidate's PDF resume.
        
        Args:
            user_id: User ID (UUID).
            
        Returns:
            str: Extracted text, or empty string if unavailable.
        """
        try:
            data = self.download_resume(user_id)
            if not data:
                return ""
            return extract_text_from_pdf(data)
        except Exception as e:
            logger.warning(f"Could not extract resume text for user {user_id}: {e}")
            return ""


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
    downloads and extracts text from local storage. If `resume_value` is already
    plain text, returns it directly.
    
    Args:
        user_id: User ID (UUID).
        resume_value: Resume field value (path or text).
        
    Returns:
        str: Extracted or plain text resume, or empty string if unavailable.
    """
    if not resume_value:
        return ""

    stripped = resume_value.strip()
    is_storage_path = stripped.startswith("resumes/") or stripped.lower().endswith(".pdf")
    if not is_storage_path:
        # Already plain text
        return stripped

    try:
        return get_storage_service().get_resume_text(user_id)
    except Exception as exc:
        logger.warning(f"Could not load resume text for user {user_id}: {exc}")
        return ""
