# Hermes Supervisor Wake (`supervisor-wake`)

🌐 **Languages:** [English](README.md) | [Русский](README.ru.md) | [Español](README.es.md) | [Français](README.fr.md) | [Italiano](README.it.md) | [Deutsch](README.de.md) | [简体中文](README.zh-CN.md) | [Norsk](README.no.md)

> Hermes skill with a secondary LLM supervisor that detects `HTTP 429` rate limits, parses reset times, and automatically wakes the primary session via `/retry`.

## How It Works

When a subscription provider (ChatGPT / Codex / Anthropic) hits its usage quota (`HTTP 429: The usage limit has been reached`), a standard Hermes session stops and waits for a manual `/retry` after the quota resets.

This skill solves the issue using a two-model architecture:
1. **The Primary Model** tracks task progress in `TASK_STATE.md` and launches a background supervisor script at startup.
2. **The Secondary Supervisor Model** (local Ollama or backup API) monitors the primary `tmux` pane.
3. Upon detecting `HTTP 429` or a connection error, the supervisor model parses the error output, calculates the exact wait time until quota reset (`Limit resets at HH:MM (in Xh Ym)`), sleeps until reset, and automatically sends `/retry` plus a resume command based on `TASK_STATE.md`.

```text
[Primary Model (Codex/ChatGPT)] ──(writes progress)──> [TASK_STATE.md]
        │                                                    ▲
  (hits HTTP 429)                                            │
        ▼                                            (reads upon wake-up)
[wake_supervisor.sh] ──(sends error output)──> [Supervisor Model (Ollama / API)]
        ▲                                                    │
        └─────────(returns JSON: wait_seconds, /retry)───────┘
```

## Requirements

* **Hermes Agent**
* **tmux** (the primary session must run inside `tmux`)
* **Python 3**
* **Secondary Model** independent of your primary quota (e.g., a local model via `ollama` or an API provider like OpenRouter).

> [!WARNING]
> **Must run inside `tmux`!**
> If your Hermes session was started outside of `tmux`, the supervisor script will **not** be able to read the terminal output or send `/retry`, because Linux isolates standard `pts` terminals from external input injection.
>
> **Already hit `HTTP 429` without `tmux`?**
> 1. Exit the stalled session (`Ctrl+C`).
> 2. Start a `tmux` session and resume your last conversation:
>    ```bash
>    tmux new -s hermes
>    hermes --continue
>    ```
> 3. Once resumed inside `tmux`, send a prompt to continue using `supervisor-wake` (or wait for the quota reset and run `/retry`).




## Installation

1. Clone the repository into the Hermes skills directory:
   ```bash
   mkdir -p ~/.hermes/skills/workflow
   git clone https://github.com/khapa77/supervisor-wake.git ~/.hermes/skills/workflow/supervisor-wake
   ```

2. Make the supervisor script executable:
   ```bash
   chmod +x ~/.hermes/skills/workflow/supervisor-wake/scripts/wake_supervisor.sh
   ```

## Usage

1. Start `tmux` and launch Hermes:
   ```bash
   tmux new -s hermes
   hermes
   ```

2. Instruct Hermes to use the skill and specify your secondary model (from `hermes model list`):
   ```text
   Use the supervisor-wake skill with secondary model ollama/qwen2.5:7b.
   Task: analyze all files in the project and write unit tests.
   ```

3. Once all steps are finished, the primary model writes `STATUS: DONE` to `TASK_STATE.md`, and the supervisor exits cleanly.

## Debugging & Management

* **View live supervisor logs:**
  ```bash
  tail -f /tmp/hermes_supervisor.log
  ```
* **Manually stop the background supervisor:**
  ```bash
  pkill -f wake_supervisor.sh
  ```

## Supervisor Script Flags (`scripts/wake_supervisor.sh`)

* `--target-pane <pane>`: Target `tmux` pane to monitor (default: `hermes:0.0`).
* `--watcher-provider <provider>`: Hermes provider for the secondary supervisor model, e.g., `openrouter`, `ollama` (default: `openrouter`).
* `--watcher-model <model>`: Secondary supervisor model identifier (default: `@preset/ha-doctor-free`).
* `--reset-status`: Remove a stale `STATUS: DONE` marker from `TASK_STATE.md` before starting the watcher loop.

## Repository Structure

```text
supervisor-wake/
├── SKILL.md                      # Instructions for the primary Hermes model
├── scripts/
│   └── wake_supervisor.sh        # Background watcher & bridge to the secondary model
├── README.md                     # English
├── README.ru.md                  # Russian
├── README.es.md                  # Spanish
├── README.fr.md                  # French
├── README.it.md                  # Italian
├── README.de.md                  # German
├── README.zh-CN.md               # Simplified Chinese
└── README.no.md                  # Norwegian
```
