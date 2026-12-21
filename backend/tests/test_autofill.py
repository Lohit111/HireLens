import asyncio
import base64
import struct
from unittest.mock import AsyncMock, MagicMock
from uuid import uuid4

import httpx
import pytest
from pydantic import ValidationError

import main
from services import worker_control as control
from services.auto_fill_agent import adb, autofill
from services.auto_fill_agent.autofill import Action
from services.auto_fill_agent.runner import autofill_runtime, poll_chrome

PNG = b"\x89PNG\r\n\x1a\n" + b"\0" * 8 + struct.pack(">II", 1001, 2001)
PROFILE = {"name": "Alex Smith", "email": "demo@example.com", "resume": "Python",
           "additional_info": "Available in July"}
PACKAGE = "org.browser"
CHROME = "com.android.chrome"


@pytest.fixture
def demo(monkeypatch):
    monkeypatch.setattr(autofill, "load_candidate", AsyncMock(return_value=PROFILE))
    model = MagicMock()
    monkeypatch.setattr(autofill, "get_gemini_chat_model", lambda **kw: model)
    planner = model.with_structured_output.return_value
    planner.ainvoke = AsyncMock()
    monkeypatch.setattr(adb, "devices", AsyncMock(return_value=["phone"]))
    monkeypatch.setattr(adb, "screenshot", AsyncMock(return_value=PNG))
    monkeypatch.setattr(adb, "require_package", AsyncMock())
    for name in ("tap", "inject", "scroll_down", "dismiss_keyboard"):
        monkeypatch.setattr(adb, name, AsyncMock())
    return planner.ainvoke


async def run(allow=False, check=lambda: None):
    return await autofill.run(uuid4(), "phone", PACKAGE, allow, 5, check, lambda *args: None)


@pytest.mark.asyncio
async def test_screenshot_loop(demo):
    image = PNG[:16] + struct.pack(">II", 1240, 2772)
    adb.screenshot.return_value = image
    demo.side_effect = [Action(x=220, y=214, text="Alex Smith"), Action(x=100, y=100),
                        Action(swipe=True), Action(x=500, y=900, submit=True)]
    assert await autofill.run(uuid4(), "phone", CHROME, True, 5, lambda: None,
                              lambda *args: None) == "submit_tapped"
    assert demo.await_count == adb.screenshot.await_count == 4
    assert adb.tap.await_count == 3
    adb.tap.assert_any_await("phone", 273, 593)
    adb.inject.assert_awaited_once_with("phone", "Alex Smith")
    adb.scroll_down.assert_awaited_once_with("phone", 1240, 2772)
    assert adb.dismiss_keyboard.await_count == 4
    autofill.load_candidate.assert_awaited_once()
    assert autofill.load_candidate.await_args.kwargs["for_autofill"] is True
    for call in demo.await_args_list:
        assert "use the resume" in call.args[0][0].content
        payload = call.args[0][1].content
        assert all(v in payload[0]["text"] for v in PROFILE.values())
        assert payload[1]["image_url"]["url"].endswith(base64.b64encode(image).decode())


@pytest.mark.asyncio
async def test_submit_gate(demo):
    demo.return_value = Action(x=100, y=100, submit=True)
    assert await run() == "ready_for_review"
    adb.tap.assert_not_awaited()


@pytest.mark.asyncio
async def test_stop(demo):
    demo.return_value = Action()
    assert await run() == "needs_review"
    adb.tap.assert_not_awaited()


@pytest.mark.asyncio
async def test_cancel_between_tap_and_typing(demo):
    demo.return_value = Action(x=220, y=214, text="Alex")
    def check():
        if adb.tap.await_count:
            raise adb.Stop("cancelled")

    with pytest.raises(adb.Stop, match="cancelled"):
        await run(check=check)
    adb.inject.assert_not_awaited()


@pytest.mark.asyncio
async def test_app_changed(demo):
    demo.return_value = Action(x=100, y=100)
    adb.require_package.side_effect = [None, adb.Stop("app_changed")]
    with pytest.raises(adb.Stop, match="app_changed"):
        await run()
    adb.tap.assert_not_awaited()


@pytest.mark.asyncio
async def test_chrome_transitions(monkeypatch):
    candidate = uuid4()
    runner = MagicMock()
    runner.task.done.return_value = False
    monkeypatch.setattr(adb, "devices", AsyncMock(return_value=["phone"]))
    monkeypatch.setattr(adb, "foreground_package", AsyncMock(side_effect=[
        CHROME, PACKAGE, CHROME, CHROME, None, CHROME, PACKAGE, CHROME,
        asyncio.CancelledError(),
    ]))
    monkeypatch.setattr(asyncio, "sleep", AsyncMock())
    with pytest.raises(asyncio.CancelledError):
        await poll_chrome(runner, candidate)
    assert runner.start.call_count == 2
    runner.start.assert_called_with(candidate, "phone", CHROME, allow_submit=False, max_steps=25)
    runner.task.cancel.assert_called_once()


@pytest.mark.asyncio
async def test_chrome_package(monkeypatch):
    focus = b"  mCurrentFocus=Window{25bd859 u0 com.android.chrome/com.google.android.apps.chrome.Main}"
    monkeypatch.setattr(adb, "run", AsyncMock(return_value=focus))
    await adb.require_package("phone", CHROME)
    with pytest.raises(adb.Stop, match="app_changed"):
        await adb.require_package("phone", PACKAGE)


@pytest.mark.parametrize("invalid", [{"x": 1}, {"swipe": True, "x": 1, "y": 1},
    {"x": 5000, "y": 2}, {"submit": True}, {"text": "abc", "x": 1, "y": 1, "submit": True}])
def test_invalid_action(invalid):
    with pytest.raises(ValidationError):
        Action(**invalid)


@pytest.mark.asyncio
async def test_commands(monkeypatch):
    monkeypatch.setattr(adb, "run", AsyncMock(return_value=PNG))
    assert await adb.screenshot("demo") == PNG
    adb.run.assert_awaited_once_with("-s", "demo", "exec-out", "screencap", "-p")
    await adb.scroll_down("demo", 1000, 2000)
    adb.run.assert_awaited_with("-s", "demo", "shell", "input", "swipe", "500", "1500", "500", "900", "400")
    adb.run.reset_mock()
    adb.run.return_value = b"mInputShown=false"
    await adb.dismiss_keyboard("demo")
    adb.run.assert_awaited_once_with("-s", "demo", "shell", "dumpsys", "input_method")
    adb.run.return_value = b"  mInputShown=true\n"
    await adb.dismiss_keyboard("demo")
    adb.run.assert_awaited_with("-s", "demo", "shell", "input", "keyevent", "4")
    for text in ("a\nb", "a%sb"):
        with pytest.raises(adb.Stop):
            await adb.inject("demo", text)
    await adb.inject("demo", "Jane Doe & Co")
    adb.run.assert_awaited_with("-s", "demo", "shell", "input text 'Jane%sDoe%s&%sCo'")


@pytest.mark.asyncio
async def test_endpoint_start_stop(monkeypatch, tmp_path, demo):
    monkeypatch.setenv("HIRELENS_CANDIDATE_ID", str(uuid4()))
    monkeypatch.setattr(control, "ROOT", tmp_path)
    entered, release = asyncio.Event(), asyncio.Event()

    async def pending(*args):
        entered.set()
        await release.wait()
        return Action(x=100, y=100, text="Alex")

    demo.side_effect = pending
    path = "/api/autofill"
    body = {"package": PACKAGE}
    async with autofill_runtime(main.app), httpx.AsyncClient(
        transport=httpx.ASGITransport(app=main.app), base_url="http://localhost"
    ) as client:
        assert (await client.get(path)).json()["status"] == "idle"
        assert (await client.post(path, json=body, headers={"origin": "https://example.org"})).status_code == 403
        assert (await client.post(path, json=body)).status_code == 202
        await asyncio.wait_for(entered.wait(), 3)
        assert (await client.post(path, json=body)).status_code == 409
        assert (await client.delete(path)).json()["status"] == "stopping"
        release.set()
        await main.app.state.autofill.task
        assert (await client.get(path)).json()["status"] == "cancelled"
        adb.tap.assert_not_awaited()
