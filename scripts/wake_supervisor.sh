#!/usr/bin/env bash
set -euo pipefail

TARGET_PANE="hermes"
WATCHER_MODEL="ollama/qwen2.5:7b"
STATE_FILE="TASK_STATE.md"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target-pane) TARGET_PANE="$2"; shift 2 ;;
    --watcher-model) WATCHER_MODEL="$2"; shift 2 ;;
    *) shift ;;
  esac
done

echo "[$(date)] Супервизор запущен. Цель: $TARGET_PANE | Модель-наблюдатель: $WATCHER_MODEL"

while true; do
  sleep 20

  # Если задача помечена как завершенная — выходим
  if [[ -f "$STATE_FILE" ]] && grep -q "STATUS: DONE" "$STATE_FILE"; then
    echo "[$(date)] Задача завершена (STATUS: DONE). Супервизор остановлен."
    exit 0
  fi

  # Снимаем последние 35 строк из tmux-панели основной модели
  PANE_OUTPUT=$(tmux capture-pane -pt "$TARGET_PANE" -S -35 2>/dev/null || true)

  # Проверяем наличие 429 или фатальных ошибок провайдера
  if echo "$PANE_OUTPUT" | grep -Eqi "(HTTP 429|usage limit has been reached|rate-limited|Provider said:|Connection error|overloaded)"; then
    echo "[$(date)] Обнаружена ошибка / лимит в основной сессии. Запрашиваем анализ у второй модели..."

    # Передаем хвост лога второй модели, чтобы она определила секунды ожидания и действие
    LLM_DECISION=$(hermes --model "$WATCHER_MODEL" --no-tools -p "
Ты — супервизор-будильник для другой LLM. Проанализируй вывод терминала ниже и ответь СТРОГО в формате JSON без markdown:
{\"wait_seconds\": число_секунд, \"action\": \"retry_or_prompt\", \"reason\": \"краткая причина\"}

Правила:
1. Если видишь 'in Xh Ym' (например, 'in 1h 21m'), переведи в секунды и добавь 45 секунд запаса.
2. Если видишь только 'Limit resets at HH:MM', посчитай разницу от текущего времени ($(date +%H:%M)) + 45 секунд.
3. Если это временный сетевой сбой или 502/503 без указания времени — ставь wait_seconds: 60.
4. Если нужно нажать /retry — action: \"/retry\". Если сессия вылетела в shell — action: \"restart\".

Вывод терминала:
$PANE_OUTPUT
" 2>/dev/null || echo '{"wait_seconds": 300, "action": "/retry"}')

    # Извлекаем wait_seconds и action через python
    WAIT_SEC=$(python3 -c "import sys, json, re; m=re.search(r'\{.*\}', sys.stdin.read(), re.S); d=json.loads(m.group(0)) if m else {}; print(int(d.get('wait_seconds', 300)))" <<< "$LLM_DECISION")
    ACTION=$(python3 -c "import sys, json, re; m=re.search(r'\{.*\}', sys.stdin.read(), re.S); d=json.loads(m.group(0)) if m else {}; print(d.get('action', '/retry'))" <<< "$LLM_DECISION")

    echo "[$(date)] Вторая модель решила: ждать ${WAIT_SEC}с, действие: ${ACTION}"
    sleep "$WAIT_SEC"

    if [[ "$ACTION" == "restart" ]]; then
      tmux send-keys -t "$TARGET_PANE" "hermes" Enter
      sleep 5
      tmux send-keys -t "$TARGET_PANE" "Прочитай TASK_STATE.md и продолжи выполнение с незавершенного шага." Enter
    else
      # Будим основную модель через /retry
      tmux send-keys -t "$TARGET_PANE" "/retry" Enter
      sleep 4
      # На случай если /retry не подхватил контекст, дублируем контрольный толчок
      tmux send-keys -t "$TARGET_PANE" "Продолжай выполнение по TASK_STATE.md" Enter
    fi

    echo "[$(date)] Основная модель разбужена."
    # Пауза перед следующей проверкой, чтобы старое сообщение об ошибке ушло за пределы 35 строк
    sleep 60
  fi
done

