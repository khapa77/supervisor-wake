# Hermes Supervisor Wake (`supervisor-wake`)

🌐 **Idiomas:** [English](README.md) | [Русский](README.ru.md) | [Español](README.es.md) | [Français](README.fr.md) | [Italiano](README.it.md) | [Deutsch](README.de.md) | [简体中文](README.zh-CN.md) | [Norsk](README.no.md)

> Skill para Hermes con un modelo LLM supervisor secundario que detecta límites de tasa `HTTP 429`, calcula el tiempo de reinicio y reactiva automáticamente la sesión principal mediante `/retry`.

## Cómo funciona

Cuando una suscripción (ChatGPT / Codex / Anthropic) alcanza su límite de uso (`HTTP 429: The usage limit has been reached`), la sesión estándar de Hermes se detiene y espera a que el usuario envíe `/retry` manualmente tras el restablecimiento de la cuota.

Este skill resuelve el problema combinando dos modelos:
1. **El modelo principal** guarda el progreso en el archivo `TASK_STATE.md` e inicia un script supervisor en segundo plano.
2. **El segundo modelo supervisor** (Ollama local o una API de respaldo) supervisa el panel `tmux` de la sesión principal.
3. Al detectar un error `HTTP 429` o un fallo de red, el modelo supervisor analiza el mensaje, calcula el tiempo exacto hasta el reinicio (`Limit resets at HH:MM (in Xh Ym)`), espera el tiempo necesario y envía automáticamente `/retry` junto con la orden de continuar según `TASK_STATE.md`.

```text
[Modelo Principal (Codex/ChatGPT)] ──(guarda progreso)──> [TASK_STATE.md]
        │                                                       ▲
  (error HTTP 429)                                              │
        ▼                                               (lee al despertar)
[wake_supervisor.sh] ──(envía log de error)──> [Modelo Supervisor (Ollama / API)]
        ▲                                                       │
        └─────────(devuelve JSON: wait_seconds, /retry)─────────┘
```

## Requisitos

* **Hermes Agent**
* **tmux** (la sesión principal debe ejecutarse dentro de `tmux`)
* **Python 3**
* **Segundo modelo** independiente de la cuota principal (por ejemplo, un modelo local con `ollama` o un proveedor API como OpenRouter).

> [!WARNING]
> **¡Debe ejecutarse dentro de `tmux`!**
> Si la sesión de Hermes se inició fuera de `tmux`, el script supervisor **no podrá** leer la salida ni enviar `/retry`, ya que Linux aísla los terminales estándar (`pts`) contra la inyección de entrada externa.
>
> **¿Qué hacer si ya recibiste `HTTP 429` sin `tmux`?**
> 1. Cierra la sesión bloqueada (`Ctrl+C`).
> 2. Inicia una sesión de `tmux` y recupera tu última conversación:
>    ```bash
>    tmux new -s hermes
>    hermes --continue
>    ```
> 3. Una vez dentro de `tmux`, continúa la tarea usando el skill `supervisor-wake` (o espera a que se reinicie la cuota y envía `/retry`).




## Instalación

1. Clona el repositorio en la carpeta de skills de Hermes:
   ```bash
   mkdir -p ~/.hermes/skills/workflow
   git clone https://github.com/khapa77/supervisor-wake.git ~/.hermes/skills/workflow/supervisor-wake
   ```

2. Da permisos de ejecución al script supervisor:
   ```bash
   chmod +x ~/.hermes/skills/workflow/supervisor-wake/scripts/wake_supervisor.sh
   ```

## Uso

1. Inicia `tmux` y abre Hermes:
   ```bash
   tmux new -s hermes
   hermes
   ```

2. En tu prompt, indica el uso del skill y el nombre del segundo modelo (de la lista `hermes model list`):
   ```text
   Usa el skill supervisor-wake con el segundo modelo ollama/qwen2.5:7b.
   Tarea: analiza todos los archivos del proyecto y escribe pruebas unitarias.
   ```

3. Al completar todos los pasos, el modelo principal escribirá `STATUS: DONE` en `TASK_STATE.md` y el supervisor finalizará automáticamente.

## Opciones del script supervisor (`scripts/wake_supervisor.sh`)

* `--target-pane <pane>`: Panel de `tmux` de destino a monitorear (por defecto: `hermes:0.0`).
* `--watcher-provider <provider>`: Proveedor de Hermes para el modelo supervisor secundario, p. ej., `openrouter`, `ollama` (por defecto: `openrouter`).
* `--watcher-model <model>`: Identificador del modelo supervisor secundario (por defecto: `@preset/ha-doctor-free`).
* `--reset-status`: Elimina un marcador `STATUS: DONE` obsoleto de `TASK_STATE.md` antes de iniciar el bucle de vigilancia.

## Depuración y gestión

* **Ver registros (logs) del supervisor en tiempo real:**
  ```bash
  tail -f /tmp/hermes_supervisor.log
  ```
* **Detener manualmente el supervisor en segundo plano:**
  ```bash
  pkill -f wake_supervisor.sh
  ```
