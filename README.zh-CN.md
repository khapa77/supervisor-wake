# Hermes Supervisor Wake (`supervisor-wake`)

🌐 **语言:** [English](README.md) | [Русский](README.ru.md) | [Español](README.es.md) | [Français](README.fr.md) | [Italiano](README.it.md) | [Deutsch](README.de.md) | [简体中文](README.zh-CN.md) | [Norsk](README.no.md)

> 适用于 Hermes 的双模型守护技能：由第二个 LLM 监督模型捕获 `HTTP 429` 速率限制错误、解析配额重置时间，并在恢复后通过 `/retry` 自动唤醒主会话继续执行任务。

## 工作原理

当订阅服务（ChatGPT / Codex / Anthropic）耗尽使用额度（`HTTP 429: The usage limit has been reached`）时，标准的 Hermes 会话会中断，并等待用户在配额重置后手动输入 `/retry`。

本技能通过双模型协作解决这一问题：
1. **主模型** 将任务进度实时记录在 `TASK_STATE.md` 中，并在任务启动时运行后台守护脚本。
2. **第二监督模型**（本地 Ollama 或备用 API）持续监控主会话所在的 `tmux` 面板输出。
3. 一旦检测到 `HTTP 429` 或网络异常，监督模型会解析错误信息、精确计算距离配额重置的等待秒数（`Limit resets at HH:MM (in Xh Ym)`），休眠等待后自动向终端发送 `/retry` 以及基于 `TASK_STATE.md` 的继续执行指令。

```text
[主模型 (Codex/ChatGPT)] ──(写入进度)──> [TASK_STATE.md]
        │                                     ▲
  (触发 HTTP 429)                             │
        ▼                             (唤醒后读取进度)
[wake_supervisor.sh] ──(发送错误日志)──> [监督模型 (Ollama / API)]
        ▲                                     │
        └──────(返回 JSON: wait_seconds, /retry)─┘
```

## 环境要求

* **Hermes Agent**
* **tmux**（主会话必须运行在 `tmux` 中）
* **Python 3**
* **第二模型**：不受主订阅额度限制的模型（例如通过 `ollama` 运行的本地模型，或 OpenRouter 等备用 API）。

> [!WARNING]
> **必须在 `tmux` 内运行！**
> 如果当前 Hermes 会话未在 `tmux` 中启动，守护脚本将**无法**读取终端输出或发送 `/retry`，因为 Linux 会隔离普通 `pts` 终端以防止外部输入注入。
>
> **如果已在没有 `tmux` 的情况下触发了 `HTTP 429`，该怎么办？**
> 1. 退出卡住的会话（`Ctrl+C`）。
> 2. 启动 `tmux` 会话并恢复上一次对话：
>    ```bash
>    tmux new -s hermes
>    hermes --continue
>    ```
> 3. 进入 `tmux` 后，使用 `supervisor-wake` 技能继续执行任务（或等待配额重置后发送 `/retry`）。


## 安装步骤

1. 将本仓库克隆到 Hermes 的 skills 目录：
   ```bash
   mkdir -p ~/.hermes/skills/workflow
   git clone https://github.com/khapa77/supervisor-wake.git ~/.hermes/skills/workflow/supervisor-wake
   ```

2. 为守护脚本添加可执行权限：
   ```bash
   chmod +x ~/.hermes/skills/workflow/supervisor-wake/scripts/wake_supervisor.sh
   ```

## 使用方法

1. 启动 `tmux` 并进入 Hermes：
   ```bash
   tmux new -s hermes
   hermes
   ```

2. 在提示词中指定启用该技能及第二模型名称（可通过 `hermes model list` 查看）：
   ```text
   使用 supervisor-wake 技能，第二模型为 ollama/qwen2.5:7b。
   任务：分析项目中的所有文件并编写单元测试。
   ```

3. 当所有步骤完成后，主模型会在 `TASK_STATE.md` 中写入 `STATUS: DONE`，监督进程随即自动退出。

## 监控脚本参数 (`scripts/wake_supervisor.sh`)

* `--target-pane <pane>`: 要监控的目标 `tmux` 窗格（默认：`hermes:0.0`）。
* `--watcher-provider <provider>`: 备用监控模型的 Hermes 提供商，例如 `openrouter`、`ollama`（默认：`openrouter`）。
* `--watcher-model <model>`: 备用监控模型标识符（默认：`@preset/ha-doctor-free`）。
* `--reset-status`: 在启动监控循环前，从 `TASK_STATE.md` 中清除遗留的 `STATUS: DONE` 标记。

## 调试与管理

* **实时查看监督进程日志：**
  ```bash
  tail -f /tmp/hermes_supervisor.log
  ```
* **手动停止后台监督进程：**
  ```bash
  pkill -f wake_supervisor.sh
  ```
