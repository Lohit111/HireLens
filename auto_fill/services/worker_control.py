"""Local control files and process locks for the standalone autofill worker."""

import json
import os
from pathlib import Path
from uuid import UUID, uuid4

ROOT = Path(__file__).resolve().parents[1] / "storage" / "background"


def candidate_id() -> UUID | None:
    value = os.getenv("HIRELENS_CANDIDATE_ID")
    return UUID(value) if value else None


def control_path(candidate: UUID, name: str) -> Path:
    return ROOT / f"{candidate}.{name}"


def write_control(candidate: UUID, name: str, data: dict):
    ROOT.mkdir(parents=True, exist_ok=True)
    temp = ROOT / uuid4().hex
    temp.write_text(json.dumps(data), encoding="utf-8")
    temp.replace(control_path(candidate, name))


def read_control(candidate: UUID, name: str) -> dict:
    try:
        return json.loads(control_path(candidate, name).read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}


def acquire(handle):
    # OS releases the lock even if a reload kills the process.
    if os.name == "nt":
        import msvcrt
        msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
    else:
        import fcntl
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
