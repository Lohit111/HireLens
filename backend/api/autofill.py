"""Laptop-local controls for one Android application form."""

from subprocess import SubprocessError
from urllib.parse import urlsplit
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel, Field, StrictBool

from services import worker_control as control
from services.auto_fill_agent import adb


def selected_candidate() -> UUID:
    try:
        candidate = control.candidate_id()
    except ValueError:
        raise HTTPException(503, "Invalid candidate configuration")
    if not candidate:
        raise HTTPException(503, "No candidate configured")
    return candidate


def local_request(request: Request):
    hosts = {"localhost", "127.0.0.1", "::1"}
    origin = request.headers.get("origin")
    if (not request.client or request.client.host not in hosts or request.url.hostname not in hosts
            or (origin and urlsplit(origin).hostname not in hosts)):
        raise HTTPException(403, "Run autofill from the laptop on localhost")


router = APIRouter(prefix="/api/autofill", tags=["autofill"], dependencies=[Depends(local_request)])


class Start(BaseModel):
    serial: str | None = Field(default=None, pattern=r"^[A-Za-z0-9_.:-]{1,128}$")
    package: str = Field(pattern=r"^[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)+$")
    allow_submit: StrictBool = False
    max_steps: int = Field(default=25, ge=1, le=60)


@router.post("", status_code=202)
async def start(body: Start, request: Request, candidate: UUID = Depends(selected_candidate)):
    try:
        devices = await adb.devices()
    except (OSError, SubprocessError):
        raise HTTPException(503, "ADB unavailable")
    serial = body.serial or (devices[0] if len(devices) == 1 else None)
    if serial not in devices:
        raise HTTPException(409, "Connect one authorized device or specify its serial")
    try:
        return request.app.state.autofill.start(candidate, serial, body.package,
                                                body.allow_submit, body.max_steps)
    except adb.Stop:
        raise HTTPException(409, "An autofill run is already active")


@router.get("")
def status(candidate: UUID = Depends(selected_candidate)):
    return control.read_control(candidate, "autofill") or {"status": "idle"}


@router.delete("")
def stop(candidate: UUID = Depends(selected_candidate)):
    state = status(candidate)
    if state["status"] == "running":
        control.write_control(candidate, "stop", {"id": state["id"]})
        return {"status": "stopping"}
    return state
