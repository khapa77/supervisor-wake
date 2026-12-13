# Hermes Supervisor Wake (`supervisor-wake`)

🌐 **Språk:** [English](README.md) | [Русский](README.ru.md) | [Español](README.es.md) | [Français](README.fr.md) | [Italiano](README.it.md) | [Deutsch](README.de.md) | [简体中文](README.zh-CN.md) | [Norsk](README.no.md)

> Hermes-ferdighet (skill) med en sekundær LLM-overvåker som fanger opp `HTTP 429`-grenser, beregner tilbakestillingstid og automatisk vekker hovedøkten via `/retry`.

## Hvordan det fungerer

Når et abonnement (ChatGPT / Codex / Anthropic) når bruksgrensen sin (`HTTP 429: The usage limit has been reached`), stopper en vanlig Hermes-økt og venter på manuell inntasting av `/retry` etter at kvoten er tilbakestilt.

Denne ferdigheten løser problemet ved å kombinere to modeller:
1. **Hovedmodellen** lagrer fremdriften i filen `TASK_STATE.md` og starter et overvåkningsskript i bakgrunnen.
2. **Den sekundære overvåkningsmodellen** (lokal Ollama eller reserve-API) overvåker `tmux`-panelet til hovedøkten.
3. Når `HTTP 429` eller en tilkoblingsfeil oppstår, analyserer overvåkningsmodellen feilmeldingen, beregner nøyaktig ventetid til kvoten tilbakestilles (`Limit resets at HH:MM (in Xh Ym)`), venter til tiden er ute og sender automatisk `/retry` samt en kommando om å fortsette fra `TASK_STATE.md`.

```text
[Hovedmodell (Codex/ChatGPT)] ──(skriver fremdrift)──> [TASK_STATE.md]
        │                                                    ▲
  (treffer HTTP 429)                                         │
        ▼                                            (leser ved oppvåkning)
[wake_supervisor.sh] ──(sender feillogg)──> [Overvåkningsmodell (Ollama / API)]
        ▲                                                    │
        └─────────(returnerer JSON: wait_seconds, /retry)────┘
```

## Krav

* **Hermes Agent**
* **tmux** (hovedøkten må kjøre inne i `tmux`)
* **Python 3**
* **Sekundær modell** som er uavhengig av hovedabonnementets kvote (f.eks. en lokal modell via `ollama` eller en API-leverandør som OpenRouter).

> [!WARNING]
> **Må kjøres inne i `tmux`!**
> Hvis Hermes-økten ble startet utenfor `tmux`, vil ikke overvåkningsskriptet kunne lese utdata eller sende `/retry`, fordi Linux isolerer vanlige `pts`-terminaler mot ekstern inndatainjeksjon.
>
> **Hva gjør du hvis du allerede har fått `HTTP 429` uten `tmux`?**
> 1. Avslutt den fastlåste økten (`Ctrl+C`).
> 2. Start en `tmux`-økt og gjenoppta den forrige samtalen:
>    ```bash
>    tmux new -s hermes
>    hermes --continue
>    ```
> 3. Inne i `tmux` fortsetter du oppgaven med ferdigheten `supervisor-wake` (eller venter til kvoten er tilbakestilt og sender `/retry`).


## Installasjon

1. Klon repositoriet inn i Hermes sin skills-mappe:
   ```bash
   mkdir -p ~/.hermes/skills/workflow
   git clone https://github.com/khapa77/supervisor-wake.git ~/.hermes/skills/workflow/supervisor-wake
   ```

2. Gjør overvåkningsskriptet kjørbart:
   ```bash
   chmod +x ~/.hermes/skills/workflow/supervisor-wake/scripts/wake_supervisor.sh
   ```

## Bruk

1. Start `tmux` og åpne Hermes:
   ```bash
   tmux new -s hermes
   hermes
   ```

2. Angi i ledeteksten (prompten) at ferdigheten skal brukes og spesifiser navn på den sekundære modellen (fra `hermes model list`):
   ```text
   Bruk ferdigheten supervisor-wake med sekundærmodell ollama/qwen2.5:7b.
   Oppgave: analyser alle filene i prosjektet og skriv enhetstester.
   ```

3. Når alle stegene er fullført, skriver hovedmodellen `STATUS: DONE` i `TASK_STATE.md`, og overvåkeren avsluttes automatisk.

## Flagg for veileder-skript (`scripts/wake_supervisor.sh`)

* `--target-pane <pane>`: Mål-`tmux`-rute som skal overvåkes (standard: `hermes:0.0`).
* `--watcher-provider <provider>`: Hermes-leverandør for den sekundære veiledermodellen, f.eks. `openrouter`, `ollama` (standard: `openrouter`).
* `--watcher-model <model>`: Identifikator for den sekundære veiledermodellen (standard: `@preset/ha-doctor-free`).
* `--reset-status`: Fjerner en utdatert `STATUS: DONE`-markør fra `TASK_STATE.md` før overvåkningsløkken starter.

## Feilsøking og administrasjon

* **Se sanntidslogger fra overvåkeren:**
  ```bash
  tail -f /tmp/hermes_supervisor.log
  ```
* **Stopp bakgrunnsovervåkeren manuelt:**
  ```bash
  pkill -f wake_supervisor.sh
  ```
