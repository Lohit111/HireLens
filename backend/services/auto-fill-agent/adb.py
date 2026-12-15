"""Android screenshot capture and input commands."""

import asyncio
import re
import shlex
import struct
import subprocess


class Stop(Exception):
    """A fixed reason safe to include in the run status."""


async def run(*args: str) -> bytes:
    result = await asyncio.to_thread(
        subprocess.run, ["adb", *args], capture_output=True, timeout=15, check=True,
    )
    return result.stdout


async def devices() -> list[str]:
    lines = (await run("devices")).decode().splitlines()
    return [parts[0] for line in lines
            if len(parts := line.split()) >= 2 and parts[1] == "device"]


async def foreground_package(serial: str) -> str | None:
    focus = await run("-s", serial, "shell", "dumpsys window | grep mCurrentFocus")
    match = re.search(r"mCurrentFocus=Window\{[^}\n]*?\s([\w.]+)/", focus.decode(errors="replace"))
    return match.group(1) if match else None


async def require_package(serial: str, package: str):
    """Keep device actions scoped to the selected app."""
    if await foreground_package(serial) != package:
        raise Stop("app_changed")


async def screenshot(serial: str) -> bytes:
    image = await run("-s", serial, "exec-out", "screencap", "-p")
    if len(image) < 24 or not image.startswith(b"\x89PNG\r\n\x1a\n"):
        raise Stop("invalid_screenshot")
    return image


def dimensions(image: bytes) -> tuple[int, int]:
    return struct.unpack(">II", image[16:24])


async def tap(serial: str, x: int, y: int):
    await run("-s", serial, "shell", "input", "tap", str(x), str(y))


async def scroll_down(serial: str, width: int, height: int):
    x = str(width // 2)
    await run("-s", serial, "shell", "input", "swipe", x, str(height * 3 // 4),
              x, str(height * 45 // 100), "400")


async def dismiss_keyboard(serial: str):
    state = await run("-s", serial, "shell", "dumpsys", "input_method")
    if re.search(rb"\bmInputShown=true\b", state):
        await run("-s", serial, "shell", "input", "keyevent", "4")


def check_text(text: str):
    if (not text.strip() or len(text) > 300 or not text.isascii()
            or not text.isprintable() or "%" in text):
        raise Stop("unsupported_text")


async def inject(serial: str, value: str):
    check_text(value)
    await run("-s", serial, "shell", "input text " + shlex.quote(value.replace(" ", "%s")))
