#!/usr/bin/env bash
set -euo pipefail

TARGET_PANE="hermes:0.0"
WATCHER_MODEL="@preset/ha-doctor-free"
WATCHER_PROVIDER="openrouter"
STATE_FILE="TASK_STATE.md"
RESET_STATUS=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target-pane) TARGET_PANE="$2"; shift 2 ;;
    --watcher-model) WATCHER_MODEL="$2"; shift 2 ;;
    --watcher-provider) WATCHER_PROVIDER="$2"; shift 2 ;;
    --reset-status) RESET_STATUS=1; shift ;;
    *) shift ;;
  esac
done

if [[ "$RESET_STATUS" -eq 1 && -f "$STATE_FILE" ]]; then
  python3 -c "import pathlib; p = pathlib.Path('$STATE_FILE'); p.write_text('\n'.join(l for l in p.read_text().splitlines() if 'STATUS: DONE' not in l) + '\n')"
  echo "[$(date)] Cleared stale STATUS: DONE marker in $STATE_FILE"
fi

echo "[$(date)] Supervisor started. Target: $TARGET_PANE | Provider: $WATCHER_PROVIDER | Model: $WATCHER_MODEL"

while true; do
  sleep 20

  # Exit cleanly if the task is marked as completed
  if [[ -f "$STATE_FILE" ]] && grep -q "STATUS: DONE" "$STATE_FILE"; then
    echo "[$(date)] Task completed (STATUS: DONE). Supervisor stopped."
    exit 0
  fi

  # Capture the last 35 lines from the primary tmux pane
  PANE_OUTPUT=$(tmux capture-pane -pt "$TARGET_PANE" -S -35 2>/dev/null || true)

  # Check for HTTP 429 rate limits or fatal provider errors
  if echo "$PANE_OUTPUT" | grep -Eqi "(HTTP 429|usage limit has been reached|rate-limited|Provider said:|Connection error|overloaded)"; then
    echo "[$(date)] Rate limit or error detected in primary session. Requesting analysis from $WATCHER_PROVIDER/$WATCHER_MODEL..."

    LLM_DECISION=$(hermes --provider "$WATCHER_PROVIDER" -m "$WATCHER_MODEL" -t "" -z "
You are an alarm supervisor for another LLM agent. Analyze the terminal output below and reply STRICTLY in raw JSON without markdown:
{\"wait_seconds\": number_of_seconds, \"action\": \"retry_or_restart\", \"reason\": \"brief reason\"}

Rules:
1. If you see 'in Xh Ym' (e.g., 'in 1h 21m'), convert it to seconds and add a 45-second buffer.
2. If you only see 'Limit resets at HH:MM', calculate the difference from the current time ($(date +%H:%M)) plus 45 seconds (if the reset time has already passed, set wait_seconds: 5).
3. If it is a transient network error or 502/503 without a specific reset time, set wait_seconds: 60.
4. If /retry should be sent, set action: \"/retry\". If the session crashed back to the shell prompt, set action: \"restart\".

Terminal output:
$PANE_OUTPUT
" 2>/dev/null || echo '{"wait_seconds": 300, "action": "/retry"}')

    WAIT_SEC=$(python3 -c "import sys, json, re; m=re.search(r'\{.*\}', sys.stdin.read(), re.S); d=json.loads(m.group(0)) if m else {}; print(int(d.get('wait_seconds', 300)))" <<< "$LLM_DECISION")
    ACTION=$(python3 -c "import sys, json, re; m=re.search(r'\{.*\}', sys.stdin.read(), re.S); d=json.loads(m.group(0)) if m else {}; print(d.get('action', '/retry'))" <<< "$LLM_DECISION")

    echo "[$(date)] Secondary model decision: wait ${WAIT_SEC}s, action: ${ACTION}"
    sleep "$WAIT_SEC"

    if [[ "$ACTION" == "restart" ]]; then
      tmux send-keys -t "$TARGET_PANE" "hermes" Enter
      sleep 5
      tmux send-keys -t "$TARGET_PANE" "Read TASK_STATE.md and continue execution from the next incomplete step." Enter
    else
      tmux send-keys -t "$TARGET_PANE" "/retry" Enter
      sleep 4
      tmux send-keys -t "$TARGET_PANE" "Continue execution according to TASK_STATE.md" Enter
    fi

    echo "[$(date)] Primary model woken up."
    sleep 60
  fi
done
