"""Enums for HireLens database models."""

from enum import Enum


class UserRole(str, Enum):
    """User roles in the HireLens system."""

    EMPLOYER = "employer"
    CANDIDATE = "candidate"


class InterviewStatus(str, Enum):
    """Interview status lifecycle."""

    STARTED = "started"
    PROCESSING = "processing"
    PROCESSED = "processed"
