# Android application autofill

Run this worker on the laptop connected to the Android device. It uses ADB,
PostgreSQL and Gemini directly. The backend only handles profile changes and
r?sum? uploads. Start with the existing HireLens database schema.

## Setup

Install Android SDK Platform Tools, enable USB or wireless debugging and
authorize this computer. Verify the intended device with `adb devices`.
For a fresh installation in this directory, run

```powershell
uv venv --python 3.12
uv pip install -r requirements.txt
Copy-Item .env.example .env -NoClobber
```

Set DATABASE_URL, GOOGLE_API_KEY, GEMINI_MODEL and HIRELENS_CANDIDATE_ID in
`.env`. RESUME_DIR defaults to ../backend/storage/resumes relative to this
worker. If running elsewhere, point it at a local copy or mount containing
`<candidate UUID>/resume.pdf`. Plain text r?sum?s come from PostgreSQL.

## Run

The default command watches one authorized device for switches into Chrome.
It checks about once per second and stops the current run when you leave
Chrome. If Chrome is already open, switch away and back. Changing tabs
does not start another run. Automatic sessions retain the 100-step limit
and disable submission. Set HIRELENS_AUTO_CHROME=false for manual use only.

**Every switch into Chrome can share a screenshot and the candidate profile
with Gemini, including on unrelated pages.** Use a dedicated device and
trusted forms. Press Ctrl+C to exit the monitor.

```powershell
.\.venv\Scripts\python.exe main.py
```

For a single run, open the trusted form first. The default package is
com.android.chrome. Use `--package` for another browser and `--serial`
to choose among multiple devices. One form runs at a time.

```powershell
.\.venv\Scripts\python.exe main.py --once --max-steps 25
```

From another terminal in this directory, check progress or request cancellation.
Stopping the current form leaves a running monitor active. A command already
sent to Android cannot be undone.

```powershell
.\.venv\Scripts\python.exe main.py --status
.\.venv\Scripts\python.exe main.py --stop
```

## What one step does

The runner loads the selected candidate once. Every decision sends the
candidate name, email, resolved resume, previous operation and a fresh
full-screen PNG to Gemini. Screenshots are captured from
`adb exec-out screencap -p` in memory. Hide notifications and unrelated
personal information before starting. The screenshot can include anything
visible on the phone. Only run this with permission to share that data.

Coordinates range from 0 to 1000 on each axis, measured from the top left.
The worker converts them to pixels using the PNG dimensions.

| Example model output | Effect |
| --- | --- |
| `{"x":500,"y":250,"text":"Example Name"}` | Tap the field, wait 400 ms, then type |
| `{"x":150,"y":450}` | Tap a supported choice or navigation control |
| `{"swipe":true}` | Swipe upward to scroll down |
| `{"x":520,"y":910,"submit":true}` | Stop for review by default, or tap the final button once if enabled |
| `{}` | Stop when uncertain or blocked |

For an explicitly authorized submission, add `--allow-submit` to
the `--once` command. This can send a real job application. The loop stops after
the tap. A status of `submit_tapped` does not confirm the site accepted it.
Review the site's confirmation yourself.

Each step uses one screenshot, one Gemini decision and one operation.
The only screen scope check is the Android foreground package, read through
dumpsys before capture and before acting. There is no UIAutomator dump,
screenshot comparison or second model call.

Use a test form and keep the screen still. Gemini identifies empty fields,
sensitive inputs and submit buttons visually. A mistaken tap can type into
the wrong field or activate a button. The submission setting applies to
actions marked as submit by Gemini. Supported text is printable ASCII up
to 300 characters, excluding literal percent signs.

Runs stop on an app change, cancellation, device or model failure,
uncertain action, step limit (manual default 25, manual maximum 60) or ten-minute timeout.
Each model decision has a 60-second timeout. Logs show the proposed action,
normalized coordinates and completed ADB commands without logging answers.
Status files in `storage/background` contain progress and cancellation IDs.
A crash can leave an old status until the next run. No automatic resume
or submission retry occurs.
