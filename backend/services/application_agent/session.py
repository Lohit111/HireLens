"""Short-lived browser sessions, each bound to one application attempt."""

import asyncio
import logging
import secrets
from dataclasses import dataclass, field
from uuid import UUID

from fastapi import HTTPException
from sqlalchemy import select, update
from sqlalchemy.orm import undefer

from models import Application, User, database
from services.storage import extract_text_from_pdf
from .answers import remember

log = logging.getLogger(__name__)
sessions = {}
TERMINAL = {"submitted", "unconfirmed", "failed", "cancelled", "expired"}


class StopApplication(Exception):
    pass


@dataclass
class Session:
    id: UUID
    uid: UUID
    job_id: UUID
    url: str
    job: dict
    profile: dict
    resume: bytes
    token: str = field(default_factory=lambda: secrets.token_urlsafe(32))
    status: str = "started"
    message: str = "Preparing your application"
    history: list = field(default_factory=list)
    prompt: dict | None = None
    reply: asyncio.Future | None = None
    task: asyncio.Task | None = None
    submitting: bool = False

    def snapshot(self):
        return dict(id=self.id, uid=self.uid, externaljobid=self.job_id, status=self.status,
                    message=self.message, prompt=self.prompt, history=self.history.copy())

    async def persist(self, status, learned=None):
        async with database.async_session_factory.begin() as db:
            result = await db.execute(update(Application).where(
                Application.id == self.id, Application.uid == self.uid
            ).values(status=status))
            if not result.rowcount:
                raise StopApplication("This application was replaced.")
            if learned:
                user = await db.scalar(select(User).where(User.id == self.uid)
                                       .options(undefer(User.additional_info)).with_for_update())
                user.additional_info = remember(user.additional_info, *learned)
                self.profile["voluntary"] = user.additional_info
        self.status = status

    async def ask(self, kind, label, **kwargs):
        await self.persist("waiting")
        self.reply = asyncio.get_running_loop().create_future()
        self.prompt = dict(key=secrets.token_hex(12), kind=kind, label=label, **kwargs)
        self.message = "Waiting for your response"
        try:
            value = await asyncio.wait_for(self.reply, timeout=600)
        finally:
            self.reply = self.prompt = None
        self.message = "Continuing your application"
        await self.persist("running")
        return value

    def respond(self, key, answer):
        if not self.prompt or self.prompt["key"] != key or self.reply.done():
            raise HTTPException(409, "That question has already been handled.")
        choices = self.prompt.get("options")
        if answer is None and self.prompt.get("required") is False:
            self.reply.set_result(None)
            return
        if not answer or not answer.strip() or (choices and answer not in choices):
            raise HTTPException(422, "Enter an answer or choose a listed option.")
        self.reply.set_result(answer)

    async def run(self):
        status, message = "failed", "The application could not be completed."
        try:
            from .browser import complete
            await self.persist("running")
            self.profile["resume"] = await asyncio.to_thread(extract_text_from_pdf, self.resume, 50000)
            async with asyncio.timeout(2700):
                status, message = await complete(self)
        except asyncio.CancelledError:
            status, message = "cancelled", "Application stopped."
        except TimeoutError:
            status, message = "expired", "The application session timed out."
        except StopApplication as exc:
            message = str(exc)
        except Exception as exc:
            # Browser and model exception messages may contain candidate data.
            log.warning("Application %s stopped (%s)", self.id, type(exc).__name__)
        finally:
            if self.submitting and status != "submitted":
                status = "unconfirmed"
                message = "Submission could not be verified. Check your email before trying again."
            self.profile.clear()
            self.resume = b""
            self.message = message
            try:
                await self.persist(status)
            except StopApplication:
                pass
            finally:
                self.status = status
                asyncio.get_running_loop().call_later(300, sessions.pop, self.token, None)


async def expire_idle(session):
    if session.task is None and sessions.pop(session.token, None):
        await session.persist("expired")


def register(session):
    for old in list(sessions.values()):
        if old.uid == session.uid and old.job_id == session.job_id:
            sessions.pop(old.token, None)
            if old.task and not old.task.done():
                old.task.cancel()
    sessions[session.token] = session
    asyncio.get_running_loop().call_later(90, lambda: asyncio.create_task(expire_idle(session)))


async def shutdown():
    tasks = [s.task for s in sessions.values() if s.task and not s.task.done()]
    for task in tasks:
        task.cancel()
    await asyncio.gather(*tasks, return_exceptions=True)
    sessions.clear()
