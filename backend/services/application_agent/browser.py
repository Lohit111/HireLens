"""Restricted Playwright actions for candidate applications."""



import asyncio

import base64

import ipaddress

import logging

import re

from pathlib import Path

from urllib.parse import urlsplit



from playwright.async_api import async_playwright, TimeoutError as BrowserTimeout



from .answers import PRIVATE, SECRET, classify, propose

from .session import StopApplication



log = logging.getLogger(__name__)

DESCRIBE = Path(__file__).with_name("form.js").read_text(encoding="utf-8-sig")

CONTROLS = "input,textarea,select"

APPLY = re.compile(r"^(apply( now| for (this )?(job|position|role))?|start application)$", re.I)

NEXT = re.compile(r"^(next( step)?|continue|save (and|&) continue|review( application)?|proceed)$", re.I)

LOGIN = re.compile(r"^(sign in|log ?in|verify( code)?|authenticate)$", re.I)

SUBMIT = re.compile(r"^(submit( (my |your )?(job )?application)?|send application|finish|complete application|apply( now)?)$", re.I)

SUCCESS = re.compile(r"thank you for applying|thanks for applying|application (has been |was )?(successfully )?(submitted|received|sent)|we.ve received your application", re.I)

RESUME = re.compile(r"resume|r\u00e9sum\u00e9|\bcv\b|curriculum vitae", re.I)





async def public_url(url):

    try:

        parts = urlsplit(url)

        if (parts.scheme != "https" or not parts.hostname or parts.username or parts.password

                or parts.port not in (None, 443)):

            return False

        addresses = await asyncio.get_running_loop().getaddrinfo(parts.hostname, 443)

        return bool(addresses) and all(ipaddress.ip_address(a[4][0]).is_global for a in addresses)

    except (ValueError, OSError, UnicodeError):

        return False





async def guard(route):

    if await public_url(route.request.url):

        await route.continue_()

    else:

        await route.abort()





async def button(frame, pattern):

    for role in ("button", "link"):

        matches = frame.get_by_role(role, name=pattern)

        for i in range(min(await matches.count(), 12)):

            option = matches.nth(i)

            if await option.is_visible() and await option.is_enabled():

                return option

    return None





async def screenshot(page, review=False):

    masks = []

    for frame in page.frames:

        masks.append(frame.locator(

            'input[type=password],input[autocomplete=one-time-code]' if review

            else 'input,textarea,[contenteditable=true]'

        ))

    return await page.screenshot(type="jpeg", quality=65, mask=masks, full_page=review)





async def inspect(page):

    for frame in page.frames:

        if not frame.url.startswith("https://"):

            continue

        if frame != page.main_frame and not await (await frame.frame_element()).is_visible():

            continue

        fields = await frame.locator(CONTROLS).evaluate_all(DESCRIBE)

        if fields:

            return frame, fields

    return page.main_frame, []





async def write(frame, field, value, resume):

    controls = frame.locator(CONTROLS)

    target = controls.nth(field["index"])

    kind = field["kind"]

    if kind == "file":

        await target.set_input_files({"name": "resume.pdf", "mimeType": "application/pdf", "buffer": resume})

    elif kind == "radio":

        await controls.nth(field["members"][field["options"].index(value)]).check()

    elif kind == "checkbox":

        await target.set_checked(value == "Yes")

    elif kind.startswith("select"):

        await target.select_option(label=value)

    else:

        await target.fill(value)

        await target.blur()





def secret(field):

    return field["kind"] == "password" or SECRET.search(field["label"] + " " + field["name"])





async def fill(session, page, frame, fields, host, login, done):

    ordinary = [f for f in fields if not secret(f) and not PRIVATE.search(f["label"])

                and f["kind"] not in ("file", "checkbox") and not login]

    plan = {}

    if ordinary:

        session.message = f"Checking {len(ordinary)} fields on {host}"

        try:

            async with asyncio.timeout(75):

                plan = await propose(session.profile, session.job, session.history, ordinary, await screenshot(page))

        except Exception as exc:

            # Direct facts and user prompts remain usable without model output.

            log.warning("Could not draft answers (%s)", type(exc).__name__)

    for field in fields:

        label, kind = field["label"], field["kind"]

        if kind == "file":

            if not RESUME.search(label + " " + field["name"]):

                if field["required"]:

                    raise StopApplication("This form requires a document other than your resume.")

                continue

            value, mode = "resume.pdf", "known"

        elif secret(field):

            mode, value = "secret", ""

        elif login:

            mode, value = "private", ""

        else:

            mode, value = classify(field, plan.get(field["index"]), session.profile)

        if mode != "known":

            options = field["options"]

            value = await session.ask(mode, label, host=host, draft=value, options=options,

                                      remember=mode in ("ask", "verify"), required=field["required"] or login)

            if value is None:

                done.add(identity(field))

                continue

        if urlsplit(frame.url).hostname != host:

            raise StopApplication("The form changed sites. Start again to review the destination.")

        current = await frame.locator(CONTROLS).evaluate_all(DESCRIBE)

        match = next((f for f in current if f["index"] == field["index"]), None)

        if not match or any(match[k] != field[k] for k in ("name", "label", "kind", "options")):

            return

        await write(frame, field, value, session.resume)

        if kind != "file" and not login:

            # Reject invalid values before saving them as reusable information.

            target = frame.locator(CONTROLS).nth(field["index"])

            for _ in range(3):

                if await target.evaluate("el => el.validity.valid && el.getAttribute('aria-invalid') !== 'true'"):

                    break

                mode = "private" if mode == "private" else "verify"

                value = await session.ask(

                    mode, label, host=host, draft=value, options=field["options"], required=True,

                    remember=mode == "verify", correction=True,

                )

                if urlsplit(frame.url).hostname != host:

                    raise StopApplication("The form changed sites.")

                await write(frame, field, value, session.resume)

            else:

                if not await target.evaluate("el => el.validity.valid && el.getAttribute('aria-invalid') !== 'true'"):

                    raise StopApplication("The form did not accept an answer for " + label)

        done.add(identity(field))

        if mode in ("ask", "verify"):

            await session.persist("running", (label, value))

        if mode not in ("private", "secret"):

            session.history.append(dict(label=label, value=value, mode=mode))

        elif mode == "private" and not login:

            session.history.append(dict(label=label, value="Answered privately", mode=mode))





def identity(field):

    return field["name"], field["label"], field["kind"], field["index"]





async def settle(page):

    try:

        await page.wait_for_load_state("networkidle", timeout=3500)

    except BrowserTimeout:

        pass





async def review_state(frame):

    # Keep review state in memory only. Ignore hidden CSRF and session fields.

    controls = await frame.locator(CONTROLS).evaluate_all("""

        elements => elements.filter(el => !['hidden','password'].includes(el.type))

          .map(el => [el.type, el.name, el.value, el.checked, el.disabled])

    """)

    return frame.url, controls





async def submit_once(session, page, frame, host, submit):

    before = await review_state(frame)

    target = await submit.element_handle()

    image = await screenshot(page, review=True)

    await session.ask("review", "Review the completed application before sending.",

                      host=host, image=base64.b64encode(image).decode(),

                      options=["Submit application"])

    if (frame.is_detached() or await review_state(frame) != before

            or not await target.is_visible() or not await target.is_enabled()

            or not await submit.evaluate("(el, previous) => el === previous", target)):

        raise StopApplication("The page changed during review. Nothing was sent.")

    confirmation = frame.get_by_text(SUCCESS).first

    if await confirmation.is_visible():

        raise StopApplication("The site already shows a submission confirmation.")

    await session.persist("submitting")

    session.submitting = True

    session.message = "Checking submission confirmation"

    await target.click()

    try:

        await confirmation.wait_for(state="visible", timeout=12000)

    except BrowserTimeout:

        raise StopApplication("Submission could not be confirmed.")

    return "submitted", "The employer confirmed receiving your application."





async def drive(session, page):

    approved = set()

    done = set()

    has_form = False

    for _ in range(40):

        await settle(page)

        frame, fields = await inspect(page)

        host = urlsplit(frame.url).hostname

        if not host or not await public_url(frame.url):

            raise StopApplication("This application requires a public HTTPS site.")

        if host not in approved:

            await session.ask("site", "Allow the agent to enter your information on this site?",

                              host=host, options=["Allow site"])

            approved.add(host)

        if len(fields) > 100:

            raise StopApplication("This form has too many fields for one step.")

        login_button = await button(frame, LOGIN)

        login = any(secret(f) for f in fields) or (

            login_button is not None and bool(fields) and len(fields) <= 2

            and all(re.search(r"email|user.?name|login|remember", f["label"], re.I) for f in fields)

        )

        pending = [f for f in fields if identity(f) not in done and

                   (not f["populated"] or f["invalid"] or f["kind"] in ("radio", "checkbox"))]

        if pending:

            await fill(session, page, frame, pending, host, login, done)

            if not login:

                has_form = True

            # Include conditional controls that appeared while answering.

            for f in pending:

                if f["kind"] == "file" and not f["required"] and not RESUME.search(f["label"] + " " + f["name"]):

                    done.add(identity(f))

            continue

        if any(f["invalid"] for f in fields):

            invalid = next(f for f in fields if f["invalid"])

            raise StopApplication("The site rejected a value for " + invalid["label"])

        action = None

        if login:

            action = login_button or await button(frame, NEXT)

            if action:

                await session.ask("login", "Continue signing in?", host=host, options=["Sign in"])

        elif not has_form and not fields:

            action = await button(frame, APPLY)

            if action is None and login_button:

                await session.ask("login", "Open the sign-in page?", host=host, options=["Sign in"])

                action = login_button

        else:

            action = await button(frame, NEXT)

            if not action:

                submit = await button(frame, SUBMIT)

                if submit:

                    return await submit_once(session, page, frame, host, submit)

        if not action:

            raise StopApplication("No supported next step found. This site may require a manual check.")

        if urlsplit(frame.url).hostname != host:

            raise StopApplication("The website changed during this step.")

        old_url = frame.url

        old_fields = [identity(f) for f in fields]

        session.message = "Opening the next step"

        await action.click()

        await settle(page)

        if len(page.context.pages) > 1 and page.context.pages[-1] != page:

            page = page.context.pages[-1]

        else:

            new_frame, updated = await inspect(page)

            if new_frame.url == old_url and [identity(f) for f in updated] == old_fields:

                raise StopApplication("The site did not advance. Check for a sign-in or validation issue.")

        done.clear()

    raise StopApplication("The application exceeded the step limit.")





async def complete(session):

    if not await public_url(session.url):

        raise StopApplication("Only public HTTPS job listings are supported.")

    async with async_playwright() as playwright:

        browser = await playwright.chromium.launch(headless=True)

        try:

            context = await browser.new_context(accept_downloads=False, service_workers="block")

            context.set_default_timeout(12000)

            await context.route("**/*", guard)

            await context.route_web_socket("**/*", lambda socket: socket.close())

            page = await context.new_page()

            await page.goto(session.url, wait_until="domcontentloaded", timeout=30000)

            return await drive(session, page)

        finally:

            await browser.close()

