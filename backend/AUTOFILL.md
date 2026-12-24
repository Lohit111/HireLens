# Android application autofill

FastAPI polls Android's `mCurrentFocus` about once per second when exactly
one authorized device is connected and a candidate is configured. Switching
from another app to Chrome starts one run with submission disabled and a
25-step limit. Leaving Chrome stops that automatic run. If Chrome was already
open when monitoring began, switch away and back. Changing tabs inside
Chrome does not trigger a run.

This applies to **every switch into Chrome**, including unrelated pages.
Screenshots and the candidate profile go to Gemini. Use a dedicated demo
device. Set `HIRELENS_AUTO_CHROME=false` in `backend/.env` and restart FastAPI
to use manual mode only.

## Test on a demo form

1. Set `HIRELENS_CANDIDATE_ID`, `DATABASE_URL` and the existing Gemini key
   in `backend/.env`. Choose a Gemini model that supports images and structured
   output. Start FastAPI from `backend` with the virtual environment active.

   ```powershell
   python -m uvicorn main:app --host 127.0.0.1 --port 8000
   ```

2. Put Android SDK Platform Tools on the laptop's PATH. Enable USB or wireless
   debugging, approve the laptop, and run `adb devices`. Unlock the phone and
   open a trusted application form. Keep that page in the foreground.
3. Switching to Chrome starts the run automatically. For a manual start
   instead, use a second laptop terminal. The example assumes Chrome.
   Use the actual Android package of your browser. With several connected
   devices, add `serial` to the request using the value from `adb devices`.

   ```powershell
   $url = 'http://127.0.0.1:8000/api/autofill'
   $body = @{package='com.android.chrome'; allow_submit=$false; max_steps=25}
   Invoke-RestMethod -Method Post -Uri $url -ContentType 'application/json' -Body ($body | ConvertTo-Json)
   ```

4. Check progress or stop the current run.

   ```powershell
   Invoke-RestMethod -Method Get -Uri $url
   Invoke-RestMethod -Method Delete -Uri $url
   ```

The POST returns HTTP 202 with a run ID. GET returns the latest run's ID,
status, step and most recent proposed action. DELETE requests cancellation.
The worker checks cancellation before issuing inputs. An in-flight ADB
command cannot be undone. Wait for the status to change before restarting.
One laptop runs one session at a time. The API accepts local requests without
a token. Keep the backend on a trusted laptop.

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

For an explicitly authorized submission, set `allow_submit` to `true` in
the POST body. This can send a real job application. The loop stops after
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
uncertain action, step limit (default 25, maximum 60) or ten-minute timeout.
Each model decision has a 60-second timeout. Logs show the proposed action,
normalized coordinates and completed ADB commands without logging answers.
Status files in `storage/background` contain progress and cancellation IDs.
A crash can leave an old status until the next run. No automatic resume
or submission retry occurs.

## Implementation

- [API](api/autofill.py) handles start, status and stop.
- [Runner](services/auto-fill-agent/runner.py) manages the lock and task lifetime.
- [Decision loop](services/auto-fill-agent/autofill.py) validates Gemini actions.
- [ADB utilities](services/auto-fill-agent/adb.py) handle screenshots, package checks and input.
- [Job exploration](services/job_explorer_agent/runner.py) remains independent.
- The underscore-named Python modules expose the two hyphenated directories
  as importable packages. Both agents reuse the existing candidate loader
  and Gemini configuration.

Run `python -m pytest tests/test_autofill.py -q` from the backend directory.
These tests simulate Gemini and ADB. They never send an application.
