# Hermes Supervisor Wake (`supervisor-wake`)

🌐 **Sprachen:** [English](README.md) | [Русский](README.ru.md) | [Español](README.es.md) | [Français](README.fr.md) | [Italiano](README.it.md) | [Deutsch](README.de.md) | [简体中文](README.zh-CN.md) | [Norsk](README.no.md)

> Hermes-Skill mit einem zweiten LLM-Supervisor, der `HTTP 429`-Rate-Limits erkennt, die Reset-Zeit berechnet und die Hauptsitzung automatisch per `/retry` wieder aufweckt.

## Funktionsweise

Wenn ein Abonnement (ChatGPT / Codex / Anthropic) sein Nutzungslimit erreicht (`HTTP 429: The usage limit has been reached`), stoppt die normale Hermes-Sitzung und wartet auf eine manuelle Eingabe von `/retry` nach Ablauf der Sperrzeit.

Dieser Skill löst das Problem durch das Zusammenspiel zweier Modelle:
1. **Das Hauptmodell** protokolliert den Fortschritt in der Datei `TASK_STATE.md` und startet beim Beginn ein Hintergrund-Supervisor-Skript.
2. **Das zweite Supervisor-Modell** (lokales Ollama oder Backup-API) überwacht das `tmux`-Fenster der Hauptsitzung.
3. Bei einem `HTTP 429`-Fehler oder Verbindungsabbruch analysiert das Supervisor-Modell die Fehlermeldung, berechnet die genaue Wartezeit bis zum Reset (`Limit resets at HH:MM (in Xh Ym)`), wartet diese Zeit ab und sendet automatisch `/retry` sowie den Befehl zur Fortsetzung anhand von `TASK_STATE.md`.

```text
[Hauptmodell (Codex/ChatGPT)] ──(schreibt Fortschritt)──> [TASK_STATE.md]
        │                                                       ▲
  (HTTP 429 Limit)                                              │
        ▼                                               (liest nach Aufwachen)
[wake_supervisor.sh] ──(sendet Fehlerlog)──> [Supervisor-Modell (Ollama / API)]
        ▲                                                       │
        └─────────(liefert JSON: wait_seconds, /retry)──────────┘
```

## Voraussetzungen

* **Hermes Agent**
* **tmux** (die Hauptsitzung muss innerhalb von `tmux` laufen)
* **Python 3**
* **Zweites Modell**, das unabhängig vom Kontingent des Hauptmodells ist (z. B. ein lokales Modell über `ollama` oder ein API-Anbieter wie OpenRouter).

## Installation

1. Klone das Repository in das Hermes-Skills-Verzeichnis:
   ```bash
   mkdir -p ~/.hermes/skills/workflow
   git clone https://github.com<DEIN_NUTZERNAME>/<REPO_NAME>.git ~/.hermes/skills/workflow/supervisor-wake
   ```

2. Mache das Supervisor-Skript ausführbar:
   ```bash
   chmod +x ~/.hermes/skills/workflow/supervisor-wake/scripts/wake_supervisor.sh
   ```

## Verwendung

1. Starte `tmux` und öffne Hermes:
   ```bash
   tmux new -s hermes
   hermes
   ```

2. Gib im Prompt die Verwendung des Skills und den Namen des zweiten Modells an (aus `hermes model list`):
   ```text
   Nutze den Skill supervisor-wake mit dem zweiten Modell ollama/qwen2.5:7b.
   Aufgabe: Analysiere alle Dateien im Projekt und schreibe Unit-Tests.
   ```

3. Nach Abschluss aller Schritte schreibt das Hauptmodell `STATUS: DONE` in `TASK_STATE.md`, woraufhin sich der Supervisor automatisch beendet.

## Debugging & Verwaltung

* **Live-Logs des Supervisors anzeigen:**
  ```bash
  tail -f /tmp/hermes_supervisor.log
  ```
* **Hintergrund-Supervisor manuell stoppen:**
  ```bash
  pkill -f wake_supervisor.sh
  ```
