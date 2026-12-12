---
name: acpx
description: 在用户明确要求把任务委派给其他本地异构代理（Codex / Claude Code / Antigravity 及各独立 home）时，通过 acpx CLI 经标准 ACP 发起、续聊或并行执行任务。
disable-model-invocation: true
---

# acpx 跨代理委派

仅在用户明确调用并建议委派给其他本地代理时使用。不要替用户猜测模型专长或擅自跨代理委派；主代理负责审核、集成和提交。

## 核对可用代理

运行 `acpx config show` 查看已声明的 `agents` 名称（例如 `codex-openai`、`codex-wcy`、`codex-ccswitch`、`claude-anthropic`、`claude-tca`、`claude-dacint`、`agy`）。

## 调用方式

- **一次性任务（不保留会话）**：
  ```bash
  acpx --cwd <绝对路径> [--approve-reads|--approve-all] [--model <模型>] \
    <agent> exec [--config-option <key>=<value>] "<自包含任务说明>"
  ```
- **多轮可续聊任务（命名会话）**：
  ```bash
  acpx --cwd <绝对路径> <agent> sessions ensure --name <会话名>
  acpx --cwd <绝对路径> [--approve-reads|--approve-all] [--model <模型>] \
    <agent> -s <会话名> "<任务说明或追问>"
  ```
  不再需要续聊时执行 `acpx --cwd <绝对路径> <agent> sessions close <会话名>` 立刻释放会话锁（空闲 30 秒后也会自动释放）。
- 只读调研/审查任务优先传 `--approve-reads`；并行写入任务务必使用独立 git worktree 的 `--cwd`。
- 如需中断正在运行的命名会话：`acpx --cwd <绝对路径> <agent> cancel -s <会话名>`。

## 零轮询执行与双向沟通

- 在支持后台命令自动唤醒的宿主（如 AGY `run_command`、Claude Code 后台 Bash）中，直接把 `acpx` 放到后台运行并等待退出通知，**不要循环轮询**。
- 在委派提示词中明确告知子代理：遇到关键歧义、缺少信息或受阻时，不要猜测硬撑，立刻停止本轮并清晰说明阻塞点与选项，由主代理决策后通过同一命名会话 `-s <会话名>` 续聊回复。
- 子代理留下未提交改动，由主代理审查、验证并决定如何集成。
