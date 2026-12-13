---
name: supervisor-wake
description: Launches a secondary watcher model (supervisor) that monitors the primary Hermes session for HTTP 429 rate limits and failures, calculates quota reset times, and automatically wakes the primary model to resume execution.
version: 1.3.0
metadata:
  hermes:
    category: workflow
    tags: [supervisor, rate-limit, multi-model, auto-wake, 429]
---

# Supervisor Wake (Secondary Alarm Model for Rate Limits)

Use this skill for long-running or multi-step tasks so that a secondary model (such as a free OpenRouter preset or local Ollama model) monitors the primary session, catches `HTTP 429` rate limits or stalls, calculates the reset delay, and automatically wakes the primary model.

## Workflow on Task Start or Continuation

1. **Clear Old Status & Record Task State**
   - If `TASK_STATE.md` already exists in the working directory and contains `STATUS: DONE` from a previous stage, **you must remove `STATUS: DONE`** before starting the supervisor (otherwise the watcher will immediately exit, assuming the new task is already complete).
   - Create or update `TASK_STATE.md` (and synchronize `NEXT_SESSION.md` if used in the project) with the following structure:
     - `Task` and current git `HEAD` / branch (if applicable).
     - `Steps`: checklist of steps (`[x]` done, `[ ]` remaining).
     - `Next Step`: exact action to resume from.
   - Update the state file atomically after completing each step.

2. **Start the Secondary Model Supervisor**
   Check if a background supervisor is already running (`pgrep -f wake_supervisor.sh`). If not, start it in the background with the `--reset-status` flag:
   ```bash
   nohup bash ~/.hermes/skills/workflow/supervisor-wake/scripts/wake_supervisor.sh \
     --target-pane "\${TMUX_PANE:-hermes:0.0}" \
     --watcher-provider "openrouter" \
     --watcher-model "@preset/ha-doctor-free" \
     --reset-status \
     > /tmp/hermes_supervisor.log 2>&1 &
   ```
   *(If the user specified a provider/model pair like `ollama/qwen2.5:7b`, split it into `--watcher-provider ollama` and `--watcher-model qwen2.5:7b`.)*

3. **Behavior Upon Wake-Up**
   When a resume prompt arrives after a rate limit or `/retry` is triggered:
   - Read `TASK_STATE.md` (and `NEXT_SESSION.md` if present in the project).
   - Continue strictly from the first incomplete item under `Next Step`.
   - Only after **all steps of the current task are completely finished**, append `STATUS: DONE` to the end of `TASK_STATE.md` so the supervisor exits cleanly.
