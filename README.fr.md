# Hermes Supervisor Wake (`supervisor-wake`)

🌐 **Langues :** [English](README.md) | [Русский](README.ru.md) | [Español](README.es.md) | [Français](README.fr.md) | [Italiano](README.it.md) | [Deutsch](README.de.md) | [简体中文](README.zh-CN.md) | [Norsk](README.no.md)

> Skill Hermes doté d'un LLM superviseur secondaire qui détecte les limites de requêtes `HTTP 429`, calcule l'heure de réinitialisation et réveille automatiquement la session principale via `/retry`.

## Fonctionnement

Lorsqu'un abonnement (ChatGPT / Codex / Anthropic) atteint son quota d'utilisation (`HTTP 429: The usage limit has been reached`), la session Hermes standard s'arrête et attend une saisie manuelle de `/retry` après la réinitialisation du quota.

Ce skill contourne ce blocage grâce à une architecture à deux modèles :
1. **Le modèle principal** enregistre l'avancement dans le fichier `TASK_STATE.md` et lance un script superviseur en arrière-plan.
2. **Le second modèle superviseur** (Ollama en local ou API de secours) surveille le panneau `tmux` de la session principale.
3. En cas d'erreur `HTTP 429` ou de coupure réseau, le modèle superviseur analyse le message, calcule le délai exact avant réinitialisation (`Limit resets at HH:MM (in Xh Ym)`), patiente, puis envoie automatiquement `/retry` suivi de l'instruction de reprise depuis `TASK_STATE.md`.

```text
[Modèle Principal (Codex/ChatGPT)] ──(écrit l'avancement)──> [TASK_STATE.md]
        │                                                          ▲
  (erreur HTTP 429)                                                │
        ▼                                                  (lit au réveil)
[wake_supervisor.sh] ──(transmet l'erreur)──> [Modèle Superviseur (Ollama / API)]
        ▲                                                          │
        └──────────(retourne JSON : wait_seconds, /retry)──────────┘
```

## Prérequis

* **Hermes Agent**
* **tmux** (la session principale doit être lancée dans `tmux`)
* **Python 3**
* **Second modèle** indépendant du quota principal (par exemple un modèle local via `ollama` ou un fournisseur API tel qu'OpenRouter).

> [!WARNING]
> **Doit être lancé dans `tmux` !**
> Si votre session Hermes a été démarrée hors de `tmux`, le script superviseur **ne pourra pas** lire la sortie ni envoyer `/retry`, car Linux isole les terminaux `pts` contre l'injection d'entrées externes.
>
> **Que faire si vous avez déjà eu une erreur `HTTP 429` sans `tmux` ?**
> 1. Quittez la session bloquée (`Ctrl+C`).
> 2. Lancez une session `tmux` et reprenez votre dernière conversation :
>    ```bash
>    tmux new -s hermes
>    hermes --continue
>    ```
> 3. Une fois dans `tmux`, poursuivez la tâche avec le skill `supervisor-wake` (ou attendez la réinitialisation du quota et envoyez `/retry`).


## Installation

1. Clonez le dépôt dans le répertoire des skills Hermes :
   ```bash
   mkdir -p ~/.hermes/skills/workflow
   git clone https://github.com/khapa77/supervisor-wake.git ~/.hermes/skills/workflow/supervisor-wake
   ```

2. Rendez le script superviseur exécutable :
   ```bash
   chmod +x ~/.hermes/skills/workflow/supervisor-wake/scripts/wake_supervisor.sh
   ```

## Utilisation

1. Démarrez `tmux` et lancez Hermes :
   ```bash
   tmux new -s hermes
   hermes
   ```

2. Dans votre prompt, demandez l'utilisation du skill et précisez le second modèle (issu de `hermes model list`) :
   ```text
   Utilise le skill supervisor-wake avec le second modèle ollama/qwen2.5:7b.
   Tâche : analyse tous les fichiers du projet et écris des tests unitaires.
   ```

3. Une fois toutes les étapes terminées, le modèle principal inscrit `STATUS: DONE` dans `TASK_STATE.md` et le superviseur s'arrête proprement.

## Options du script superviseur (`scripts/wake_supervisor.sh`)

* `--target-pane <pane>`: Volet `tmux` cible à surveiller (par défaut : `hermes:0.0`).
* `--watcher-provider <provider>`: Fournisseur Hermes pour le modèle superviseur secondaire, par ex. `openrouter`, `ollama` (par défaut : `openrouter`).
* `--watcher-model <model>`: Identifiant du modèle superviseur secondaire (par défaut : `@preset/ha-doctor-free`).
* `--reset-status`: Supprime un marqueur `STATUS: DONE` obsolète de `TASK_STATE.md` avant de démarrer la boucle de surveillance.

## Débogage et gestion

* **Consulter les logs du superviseur en direct :**
  ```bash
  tail -f /tmp/hermes_supervisor.log
  ```
* **Arrêter manuellement le superviseur en arrière-plan :**
  ```bash
  pkill -f wake_supervisor.sh
  ```
