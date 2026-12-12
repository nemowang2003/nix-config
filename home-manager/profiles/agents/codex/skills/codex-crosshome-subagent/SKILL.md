---
name: codex-crosshome-subagent
description: 在用户明确要求时，把独立任务委派给另一个 CODEX_HOME 的 Codex，并收集结果、追问或中断。
---

# 跨 home 子代理

仅在用户明确要求跨 home 委派时使用。保持主代理负责规划、审查、提交和集成。
使用 `codex-crosshome-subagent` MCP；不要通过 shell 启动另一份 Codex 来替代。

## 发现工具

MCP 已启用，但工具默认延迟加载。用 tool-search 或当前 Code Mode 的工具目录发现
`codex-crosshome-subagent` 命名空间；只查询本次需要的工具定义，不打印全部目录。
若提供 `ALL_TOOLS`，可按工具名筛选 `crosshome`，先读取名称和描述，再调用
对应的 `tools.<发现的名称>`。不同客户端的规范化名称不同，不猜测完整名称。
工具调用返回的是 MCP 包装结果，优先读取 `structuredContent`，否则读取文本块。
缺少这些发现入口或找不到此命名空间时说明限制；不要自行修改配置或启用被禁用的服务。

## 委派与收集

1. 调用 `backends`，确认可用 home 和配置的模型/provider。使用用户指定的 backend；
   未指定且无法从任务推断时先澄清，不猜测哪个账号或 provider 更合适。
2. 用 `spawn_agent(backend, task_name, message, cwd, ...)` 启动。`message` 必须自包含：
   给出目标、必要文件、允许修改范围、约束和验收方式。不会继承主会话历史。
   `cwd` 使用绝对路径；默认只读。实施任务显式选 `sandbox="workspace-write"`，
   并行写入先建立独立 worktree。沿用用户指定的模型/effort，否则使用目标 home 默认值。
3. 保存返回的 `agent_id`，后续 `target` 和 `targets` 均使用该 ID；`task_name` 仅作标签。
   核对返回的实际 model/provider；已运行 daemon 可能尚未加载磁盘上的新配置。
4. 启动后继续能独立推进的工作。需要结果时调用
   `wait_agent(targets=[agent_id, ...])`，默认等 60 秒。预计还要更久时可传
   `timeout_ms=120000`，一次最多等待 10 个 ID。
   有代理结束或结果不确定时提前返回，超时不等于任务失败。没有自动回到主代理的完成消息，
   必须主动 wait 或 `agent_status(target)` 收集。只输出本次需要的结果，避免反复打印旧内容。
5. `followup_task(target, message, reasoning_effort?)` 在已结束的同一线程继续任务。
   它不会向运行中的代理投递 mailbox 消息；需要改向时先 `interrupt_agent(target)`，
   再等状态确认为结束后追问。中断只返回请求结果，不代表已停止。
6. 主代理检查产物与测试，按仓库要求提交和集成。子代理留下未提交改动。

## 恢复与边界

- `list_agents` 只列最近任务的精简缓存信息，不带正文；MCP 重连后用 `agent_status`
  刷新真实状态。默认只返回最后一条完整 agent 消息，最多 12,000 字符，截断有标记。
- 提交超时或状态 `unknown` 时先检查返回的 ID，或用 list 找回；不要直接重复 spawn。
- MCP 断开只停止观察，daemon 任务继续执行。停止等待不会取消任务。
- 这是外部跨 home 线程，不是原生子代理树：没有历史 fork、父代理 mailbox、原生完成通知
  或原生子代理 UI。工具名相近不表示拥有这些能力。
- worker 禁用原生子代理、hooks 和 home 顶层配置中的 MCP，且不支持交互式审批；
  沙箱内不能完成的操作应交回主代理，不通过提高权限绕过。
