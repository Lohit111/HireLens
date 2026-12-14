"""Device-specific ADB operations. Never send key events or shell scripts."""

import asyncio
import re
import shlex
import subprocess
from urllib.parse import urlsplit
from uuid import uuid4
from xml.etree import ElementTree as ET

_SENSITIVE = re.compile(
    r"password|passwd|passcode|passphrase|secret|one.?time|verification|verify|security|"
    r"authenticat|two.?factor|credit|debit|payment|billing|card.?num|expiry|expiration|"
    r"bank|account.?num|routing|swift|tax.?id|social.?security|national.?id|passport|"
    r"cardholder|card.?holder|card.?no|debit|pay.?pal|wallet|login|sign.?in|"
    r"driver.?s?.?license|salary|compensation|ethnicity|marital|"
    r"aadhaar|aadhar|pan.?card|birth|medical|health|disabil|religion|ethnic|gender|"
    r"sexual|race\b|veteran|biometric|recovery|token|captcha|"
    r"\b(pin|otp|cvv|cvc|ssn|iban|upi|ifsc|dob|pan|2fa|mfa|pwd|code)\b", re.I,
)


def sensitive(text: str) -> bool:
    words = re.sub(r"([a-z])([A-Z])", r"\1 \2", text).replace("_", " ")
    return bool(_SENSITIVE.search(words) or _SENSITIVE.search(text)
                or re.search(r"otp|cvv|cvc|ssn|pwd", text, re.I))


async def run(*args: str) -> str:
    result = await asyncio.to_thread(
        subprocess.run, ["adb", *args], capture_output=True, timeout=12, check=True,
    )
    return result.stdout.decode("utf-8", errors="replace")


async def devices() -> list[str]:
    return [parts[0] for line in (await run("devices")).splitlines()
            if len(parts := line.split()) >= 2 and parts[1] == "device"]


async def connected(serial: str) -> bool:
    return serial in await devices()


def editable(node) -> bool:
    return (node.get("editable") == "true"
            or node.get("class", "").endswith(("EditText", "AutoCompleteTextView")))


def parse_field(xml: str, package: str, link: str | None = None) -> dict | None:
    root = ET.fromstring(xml[xml.index("<hierarchy"):xml.rindex("</hierarchy>") + 12])
    nodes = list(root.iter("node"))
    if link:
        bars = [n for n in nodes if n.get("package") == package and
                n.get("resource-id", "").endswith((":id/url_bar", ":id/mozac_browser_toolbar_url_view"))]
        if len(bars) != 1 or bars[0].get("focused") == "true":
            return None
        address = bars[0].get("text", "").strip()
        current = urlsplit(address if "://" in address else "https://" + address)
        target = urlsplit(link)
        if (current.scheme != "https" or current.netloc != target.netloc
                or current.path.rstrip("/") not in ("", target.path.rstrip("/"))):
            return None
    focused = [n for n in nodes if n.get("focused") == "true" and editable(n)]
    if len(focused) != 1:
        return None
    field = focused[0]
    if (field.get("package") != package or field.get("enabled") != "true"
            or field.get("password") != "false" or field.get("text", "")
            or field.get("visible-to-user") == "false"):
        return None

    index = nodes.index(field)
    nearby = []
    for node in nodes[max(0, index - 4):index + 3]:
        if node.get("package") != package or editable(node) or node.get("password") == "true":
            continue
        label = node.get("text") or node.get("content-desc")
        if label and len(label) <= 160:
            nearby.append(label)
    context = {key: field.get(key, "") for key in (
        "package", "resource-id", "content-desc", "hint", "label", "text", "bounds", "class",
    )}
    if sensitive(" ".join([*context.values(), *nearby, field.get("input-type", "")])):
        return None
    return {**context, "nearby": nearby, "index": index}


async def focused_field(serial: str, package: str, link: str | None = None) -> dict | None:
    # exec-out has no controlling terminal. Use a private transient dump
    # and clean it up in the same Android shell even on a failed dump.
    path = f"/data/local/tmp/hirelens-{uuid4().hex}.xml"
    xml = await run("-s", serial, "shell",
                    f"umask 077; trap 'rm -f {path}' EXIT; "
                    f"uiautomator dump {path} >/dev/null && cat {path}")
    return await asyncio.to_thread(parse_field, xml, package, link)


async def inject(serial: str, value: str):
    # Android input text interprets %s as a space. Reject literal escapes,
    # newlines, unsupported characters and control keys.
    if not value or len(value) > 300 or not value.isascii() or not value.isprintable() or "%" in value:
        return
    await run("-s", serial, "shell", "input text " + shlex.quote(value.replace(" ", "%s")))
