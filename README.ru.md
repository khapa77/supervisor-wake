# Hermes Supervisor Wake (`supervisor-wake`)

> Hermes skill with a secondary LLM supervisor that detects `HTTP 429` rate limits, parses reset times, and automatically wakes the primary session via `/retry`.

## Как это работает

Когда подписка (ChatGPT / Codex / Anthropic) исчерпывает лимит запросов (`HTTP 429: The usage limit has been reached`), стандартная сессия Hermes останавливается и ждет ручного ввода `/retry` после сброса квоты.

Этот скилл решает проблему в связке из двух моделей:
1. **Основная модель** ведет чекпоинт прогресса в файле `TASK_STATE.md` и при старте запускает фоновый скрипт-супервизор.
2. **Вторая модель-супервизор** (локальная Ollama или резервный API) следит за панелью `tmux` основной сессии.
3. При появлении `HTTP 429` или сетевого сбоя вторая модель анализирует текст ошибки, вычисляет точное время до сброса лимита (`Limit resets at HH:MM (in Xh Ym)`), выжидает паузу и автоматически отправляет `/retry` + команду продолжения работы по `TASK_STATE.md`.

```text
[Основная модель (Codex/ChatGPT)] ──(пишет прогресс)──> [TASK_STATE.md]
        │                                                    ▲
  (ловит HTTP 429)                                           │
        ▼                                            (читает после пробуждения)
[wake_supervisor.sh] ──(передает лог ошибки)──> [Вторая модель (Ollama / API)]
        ▲                                                    │
        └─────────(возвращает JSON: wait_seconds, /retry)────┘
```

## Требования

* **Hermes Agent**
* **tmux** (основная сессия должна быть запущена внутри `tmux`)
* **Python 3**
* **Вторая модель**, не зависящая от лимитов основной подписки (например, локальная модель через `ollama` или API-провайдер вроде OpenRouter).

> [!WARNING]
> **Обязательно запускайте Hermes внутри `tmux`!**
> Если текущая сессия запущена без `tmux`, скрипт-супервизор **не сможет** дотянуться до неё, прочитать вывод ошибки и нажать `/retry`, так как чужой терминал (`pts`) изолирован в Linux от инъекции ввода.
>
> **Что делать, если вы уже поймали `HTTP 429` без `tmux`?**
> 1. Закройте зависший Hermes (`Ctrl+C`).
> 2. Откройте `tmux` и подхватите последнюю сессию из истории:
>    ```bash
>    tmux new -s hermes
>    hermes --continue
>    ```
> 3. Внутри `tmux` продолжите выполнение задачи со скиллом `supervisor-wake` (или дождитесь сброса квоты и отправьте `/retry`).



## Установка

1. Клонируйте репозиторий в папку скиллов Hermes:
   ```bash
   mkdir -p ~/.hermes/skills/workflow
   git clone https://github.com/khapa77/supervisor-wake.git ~/.hermes/skills/workflow/supervisor-wake
   ```

2. Сделайте скрипт супервизора исполняемым:
   ```bash
   chmod +x ~/.hermes/skills/workflow/supervisor-wake/scripts/wake_supervisor.sh
   ```

## Использование

1. Запустите `tmux` и откройте Hermes:
   ```bash
   tmux new -s hermes
   hermes
   ```

2. В промпте укажите использование скилла и имя второй модели (из списка `hermes model list`):
   ```text
   Используй скилл supervisor-wake, вторая модель — ollama/qwen2.5:7b.
   Задача: проанализируй все файлы в проекте и напиши тесты.
   ```

3. После завершения всех шагов основная модель запишет `STATUS: DONE` в `TASK_STATE.md`, и супервизор автоматически завершит работу.

## Отладка и управление

* **Просмотр логов супервизора:**
  ```bash
  tail -f /tmp/hermes_supervisor.log
  ```
* **Остановка фонового супервизора вручную:**
  ```bash
  pkill -f wake_supervisor.sh
  ```

## Флаги скрипта супервизора (`scripts/wake_supervisor.sh`)

* `--target-pane <pane>`: Целевая панель `tmux` для мониторинга (по умолчанию: `hermes:0.0`).
* `--watcher-provider <provider>`: Провайдер Hermes для резервной модели-супервизора, например `openrouter`, `ollama` (по умолчанию: `openrouter`).
* `--watcher-model <model>`: Идентификатор резервной модели-супервизора (по умолчанию: `@preset/ha-doctor-free`).
* `--reset-status`: Удалить устаревший маркер `STATUS: DONE` из `TASK_STATE.md` перед запуском цикла наблюдения.

## Структура репозитория

```text
supervisor-wake/
├── SKILL.md                      # Инструкции для основной модели Hermes
├── scripts/
│   └── wake_supervisor.sh        # Фоновый наблюдатель и мост ко второй модели
└── README.md
```
