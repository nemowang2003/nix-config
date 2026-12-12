---
name: codex-crosshome-subagent
description: 在用户明确要求时，把任务委派给 wcy（GPT）或 ccswitch（DeepSeek）的 Codex，并收集结果。
disable-model-invocation: true
---

仅在用户明确要求跨 home 委派时使用此技能。普通委派使用 AGY 的原生子代理。主代理负责审核、集成和提交。

1. 从系统提供的 MCP 目录找到插件的 `codex-crosshome-subagent` 服务。AGY 会给插件服务名加 `crosshome_` 前缀，调用 `call_mcp_tool` 时使用目录中实际登记的完整名字。只读取本次需要的工具 schema，先用 `backends` 核对后端及模型，再按用户指定的后端委派。
2. 用 `spawn_agent` 传入绝对工作目录，以及含目标、范围和验收方式的独立任务说明。默认只读。用户授权写入时才用 `workspace-write`，并行写入使用独立 worktree。
3. 保存 `agent_id`。用 `wait_agent` 收集结果，默认等待 60 秒，单次最多 120 秒。任务超时仍可继续运行，用 `agent_status` 核对，避免重复启动。
4. 已结束的任务可用 `followup_task` 继续。运行中需要改向时，用 `interrupt_agent` 停止并确认状态，再发送后续任务。

Crosshome 线程与 AGY 的子代理面板独立。主代理负责收取结果，并验证子代理的产物。
