# Hermes Supervisor Wake (`supervisor-wake`)

🌐 **Lingue:** [English](README.md) | [Русский](README.ru.md) | [Español](README.es.md) | [Français](README.fr.md) | [Italiano](README.it.md) | [Deutsch](README.de.md) | [简体中文](README.zh-CN.md) | [Norsk](README.no.md)

> Skill per Hermes con un secondo modello LLM supervisore che rileva i limiti di frequenza `HTTP 429`, calcola l'orario di ripristino e riattiva automaticamente la sessione principale tramite `/retry`.

## Come funziona

Quando un abbonamento (ChatGPT / Codex / Anthropic) esaurisce la quota disponibile (`HTTP 429: The usage limit has been reached`), la sessione standard di Hermes si interrompe e attende l'invio manuale di `/retry` al ripristino del limite.

Questa skill risolve il problema combinando due modelli:
1. **Il modello principale** salva lo stato di avanzamento nel file `TASK_STATE.md` e avvia in background uno script supervisore.
2. **Il secondo modello supervisore** (Ollama locale o API di backup) monitora il pannello `tmux` della sessione principale.
3. Quando rileva un errore `HTTP 429` o un problema di rete, il modello supervisore analizza il messaggio, calcola il tempo esatto fino al ripristino (`Limit resets at HH:MM (in Xh Ym)`), attende la scadenza e invia automaticamente `/retry` insieme al comando per riprendere da `TASK_STATE.md`.

```text
[Modello Principale (Codex/ChatGPT)] ──(salva progressi)──> [TASK_STATE.md]
        │                                                         ▲
  (errore HTTP 429)                                               │
        ▼                                                 (legge al risveglio)
[wake_supervisor.sh] ──(invia log errore)──> [Modello Supervisore (Ollama / API)]
        ▲                                                         │
        └──────────(restituisce JSON: wait_seconds, /retry)───────┘
```

## Requisiti

* **Hermes Agent**
* **tmux** (la sessione principale deve essere avviata dentro `tmux`)
* **Python 3**
* **Secondo modello** indipendente dai limiti dell'abbonamento principale (es. modello locale tramite `ollama` o provider API come OpenRouter).

> [!WARNING]
> **Deve essere eseguito dentro `tmux`!**
> Se la sessione Hermes è stata avviata fuori da `tmux`, lo script supervisore **non potrà** leggere l'output né inviare `/retry`, poiché Linux isola i terminali `pts` dall'iniezione di input esterni.
>
> **Cosa fare se hai già ricevuto `HTTP 429` senza `tmux`?**
> 1. Chiudi la sessione bloccata (`Ctrl+C`).
> 2. Avvia una sessione `tmux` e riprendi l'ultima conversazione:
>    ```bash
>    tmux new -s hermes
>    hermes --continue
>    ```
> 3. Una volta dentro `tmux`, continua l'attività con la skill `supervisor-wake` (oppure attendi il ripristino della quota e invia `/retry`).



## Installazione

1. Clona il repository nella cartella delle skill di Hermes:
   ```bash
   mkdir -p ~/.hermes/skills/workflow
   git clone https://github.com/khapa77/supervisor-wake.git ~/.hermes/skills/workflow/supervisor-wake
   ```

2. Rendi eseguibile lo script supervisore:
   ```bash
   chmod +x ~/.hermes/skills/workflow/supervisor-wake/scripts/wake_supervisor.sh
   ```

## Utilizzo

1. Avvia `tmux` e lancia Hermes:
   ```bash
   tmux new -s hermes
   hermes
   ```

2. Nel prompt specifica l'uso della skill e il nome del secondo modello (dall'elenco `hermes model list`):
   ```text
   Usa la skill supervisor-wake con il secondo modello ollama/qwen2.5:7b.
   Attività: analizza tutti i file del progetto e scrivi i test unitari.
   ```

3. Al termine di tutti i passaggi, il modello principale scriverà `STATUS: DONE` in `TASK_STATE.md` e il supervisore terminerà automaticamente.

## Flag dello script supervisore (`scripts/wake_supervisor.sh`)

* `--target-pane <pane>`: Pannello `tmux` di destinazione da monitorare (predefinito: `hermes:0.0`).
* `--watcher-provider <provider>`: Provider Hermes per il modello supervisore secondario, es. `openrouter`, `ollama` (predefinito: `openrouter`).
* `--watcher-model <model>`: Identificativo del modello supervisore secondario (predefinito: `@preset/ha-doctor-free`).
* `--reset-status`: Rimuove un marcatore `STATUS: DONE` obsoleto da `TASK_STATE.md` prima di avviare il ciclo di monitoraggio.

## Debug e gestione

* **Visualizzare i log del supervisore in tempo reale:**
  ```bash
  tail -f /tmp/hermes_supervisor.log
  ```
* **Arrestare manualmente il supervisore in background:**
  ```bash
  pkill -f wake_supervisor.sh
  ```
