---
name: delegate
description: 在用户明确要求将任务委派给其他本地异构代理（Codex / Claude Code / Antigravity 及各独立 home）时，直接调用其原生无头 CLI（支持指定模型、思考强度、只读沙箱、多轮续接与临时会话清理）。
disable-model-invocation: true
---

# 跨代理原生 CLI 委派（delegate）

仅在用户显式调用（`/delegate` 或 `$delegate`）并指定或建议委派对象时使用；不要擅自跨代理委派。主代理负责审核、集成与最终提交。

## 本地可用入口

- **Codex**：`codex`（`~/.codex-openai`）、`codex-wcy`（`~/.codex-wcy`）、`codex-ccswitch`（`~/.codex-ccswitch`）
- **Claude Code**：`claude`（`~/.claude-anthropic`）、`claude-ccswitch`（`~/.claude-ccswitch`）
- **Antigravity**：`agy`

调用时建议加 `AGENT_NOTIFY_SKIP_WECOM=1`，避免子任务的 Stop hook 重复推送到企业微信。

## 原生无头调用与续接

### Codex（`codex` / `codex-wcy` / `codex-ccswitch`）

- **首轮 / 一次性任务**（用 `-` 从 stdin 读长提示词，避免 shell 转义问题）：
  ```sh
  AGENT_NOTIFY_SKIP_WECOM=1 <cmd> exec --json -C <目录> \
    [-s read-only] [-m <模型>] [-c model_reasoning_effort=<low|medium|high|xhigh>] - <<'EOF'
  <自包含任务说明>
  EOF
  ```
  从 NDJSON 输出的 `thread.started` 提取 `thread_id`，最后一条 `item.completed`（`item.type == "agent_message"`）为回复正文。
- **多轮续接**：
  ```sh
  cd <目录> && AGENT_NOTIFY_SKIP_WECOM=1 <cmd> exec resume --json \
    [-m <模型>] [-c model_reasoning_effort=<level>] <thread_id> - <<'EOF'
  <追问或纠偏>
  EOF
  ```
- **清理临时会话**：`<cmd> delete --force <thread_id>`

### Claude Code（`claude` / `claude-ccswitch`）

- **首轮 / 一次性任务**：
  ```sh
  cd <目录> && AGENT_NOTIFY_SKIP_WECOM=1 <cmd> -p --output-format json \
    [--model <模型>] [--effort <low|medium|high>] <<'EOF'
  <自包含任务说明>
  EOF
  ```
  从输出 JSON 提取 `session_id` 与 `result`。
- **多轮续接**：
  ```sh
  cd <目录> && AGENT_NOTIFY_SKIP_WECOM=1 <cmd> -p --output-format json \
    --resume <session_id> [--model <模型>] [--effort <level>] <<'EOF'
  <追问或纠偏>
  EOF
  ```
- **清理临时会话**：删除对应 home（`~/.claude-anthropic` 或 `~/.claude-ccswitch`）下的 `projects/*/<session_id>.jsonl` 及同名子目录。

### Antigravity（`agy`）

> **注意**：`-p` 必须紧跟提示词参数，所有其它 flag 必须写在 `-p` 之前。

- **首轮 / 一次性任务**：
  ```sh
  cd <目录> && AGENT_NOTIFY_SKIP_WECOM=1 agy --output-format json \
    --disable-slash-commands [--sandbox] [--model <模型>] [--effort <none|low|medium|high|xhigh|max>] \
    -p "<自包含任务说明>"
  ```
  从输出 JSON 提取 `conversation_id` 与 `response`。
- **多轮续接**：
  ```sh
  cd <目录> && AGENT_NOTIFY_SKIP_WECOM=1 agy --output-format json \
    --disable-slash-commands --resume <conversation_id> [--model <模型>] [--effort <level>] \
    -p "<追问或纠偏>"
  ```
- **清理临时会话**：`agy conversations clean --yes <conversation_id>`

## 协作纪律

1. **读写隔离**：只读调研与独立代码审查优先加 `-s read-only`（Codex）或 `--sandbox`（AGY）；需要并行修改代码时，先 `git worktree add` 分配独立目录，完事由主代理验收合并并清理 worktree。
2. **零轮询等待**：在支持后台任务完成自动唤醒的宿主（如 AGY `run_command`）中直接后台运行并等待退出通知，不要循环轮询。
3. **遇阻即停**：在提示词中告知子代理，遇到关键歧义或缺少信息时不要瞎猜，立即结束本轮并说明阻塞点，由主代理决策后用 `resume` 续聊。
4. **不留垃圾会话**：一次性委派任务完成且无需再续聊后，按上述清理命令删除临时会话，避免污染日常 `agent-history` 与 `resume` 列表。
