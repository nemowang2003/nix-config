# Claude Code 设置逐项说明

配置入口是 [claude-code.nix](claude-code.nix)。公共设置用于 `claude`、
`claude-tca`、`claude-dacint`，后两者额外覆盖 provider 和认证设置。
一部分条目是显式固定上游默认值，方便声明、复现和调整，并非使用 Claude Code 的必需项。
`settings.json` 和主题文件由 Home Manager 以只读文件部署；持久修改在 Nix 中完成。

## 主题与界面

使用 Claude Code 的[原生自定义主题](https://code.claude.com/docs/en/terminal-config#create-a-custom-theme)。
Home Manager 的 Catppuccin 模块尚无 Claude Code 专用配置，本仓库直接复用现有
`catppuccin.sources.palette` 和 `catppuccin.flavor`。当前 flavor 为 Mocha，生成
`themes/catppuccin-mocha.json` 并部署到三个配置目录，不增加插件或 flake input。

颜色来自锁定的 Catppuccin palette：Mauve `#cba6f7` 用于 Claude 和主强调，
Lavender 用于输入边框，Blue 用于计划模式和建议，Green/Red/Yellow 用于成功、错误和警告。
diff 背景将 Green/Red 与 Base 按 15% 混合，词级高亮用 30%，拒绝编辑后的弱化背景用 8%。
用户消息和侧栏使用 Surface/Mantle，子 agent 的命名颜色也映射到同一调色板。
终端自身的背景、字体仍由终端配置控制，代码语法高亮继续由内置高亮器处理。

| 设置 | 当前值 | 作用与选择理由 |
| --- | --- | --- |
| `$schema` | SchemaStore 的 Claude Code schema URL | 为编辑器提供补全和校验信息；不向模型发送这份 schema，也不改变模型能力。 |
| `theme` | `custom:catppuccin-mocha` | 加载各配置目录中的 Mocha 主题文件。随全局 Catppuccin flavor 更新对应主题名。 |
| `tui` | `fullscreen` | 使用备用屏幕和虚拟滚动渲染，减少闪烁、改善长对话性能；滚动由 Claude Code 界面管理。 |
| `viewMode` | `default` | 使用普通对话视图，展示常规工具摘要；不默认展开全部工具输出。 |
| `syntaxHighlightingDisabled` | `false` | 保留代码块、diff、文件预览的语法高亮。字段是反向命名。 |
| `autoScrollEnabled` | `true` | fullscreen 模式跟随新输出滚动到底部。 |
| `wheelScrollAccelerationEnabled` | `false` | 关闭滚轮加速，让滚动距离更容易控制。 |
| `prefersReducedMotion` | `true` | 减少 spinner、渐变闪动等动画，保留工作状态提示。 |
| `spinnerTipsEnabled` | `false` | 隐藏工作时轮播的功能教学提示，减少干扰。 |
| `showTurnDuration` | `true` | 每轮结束后显示耗时，便于了解任务等待时间。 |
| `terminalProgressBarEnabled` | `true` | 向支持该协议的终端报告进度，可显示在标签或任务栏中；实际样式由终端决定。 |
| `preferredNotifChannel` | `terminal_bell` | 完成任务或需要输入时发送终端响铃信号；是否发声、闪烁或提醒由终端设置决定。没有增加通知 hooks。 |
| `awaySummaryEnabled` | `true` | 离开终端一段时间后返回时，显示简短会话回顾。 |

相关说明：[fullscreen](https://code.claude.com/docs/en/fullscreen)、
[终端配置](https://code.claude.com/docs/en/terminal-config)。

## 输入、回答与编辑器

| 设置 | 当前值 | 作用与选择理由 |
| --- | --- | --- |
| `language` | `简体中文` | 让模型默认用简体中文回答；不把 Claude Code 的所有界面文字翻译成中文。 |
| `outputStyle` | `default` | 使用常规软件工程助手指令，不额外启用教学、解释型或其他输出风格。 |
| `editorMode` | `normal` | 输入框使用普通键位，不开启 Vim 的 NORMAL/INSERT 模式切换。外部编辑器仍可使用 Helix。 |
| `diffTool` | `terminal` | 即使连接了 IDE，也在当前终端查看文件差异。 |
| `externalEditorContext` | `true` | `Ctrl+G` 打开外部编辑器时，把上一条回答作为 `#` 注释附在编辑内容中，方便撰写追问。 |
| `respectGitignore` | `true` | `@` 文件建议过滤 gitignore 匹配项；这只是文件建议行为，不是读取权限限制。 |
| `emojiCompletionEnabled` | `false` | 不把 `:shortcode:` 自动补全、替换为 emoji，减少输入路径和代码时的干扰。 |
| `respondToBashCommands` | `false` | 执行输入框里的 `!` shell 命令后，把输出放入上下文，不额外自动发起模型回答。模型自己调用 Bash 工具的行为不受这项控制。 |
| `autoConnectIde` | `true` | 从外部终端启动时，自动连接检测到的受支持 IDE。它不会为 Helix 创造额外的专用集成。 |
| `autoInstallIdeExtension` | `false` | 不自动向编辑器安装 Claude Code 扩展，安装由用户或 Nix 配置管理。 |

相关说明：[交互模式](https://code.claude.com/docs/en/interactive-mode)、
[输出风格](https://code.claude.com/docs/en/output-styles)。

## 会话、记忆与恢复

| 设置 | 当前值 | 作用与选择理由 |
| --- | --- | --- |
| `cleanupPeriodDays` | `180` | 将可清理会话和其他应用数据的保留期从默认 30 天延长到 180 天，方便恢复旧任务；仍会按上游规则清理，不能当作永久归档。 |
| `autoMemoryEnabled` | `true` | 允许 Claude 把有复用价值的项目知识写入自动记忆，并在后续会话加载。各 provider 的配置目录分开，因此自动记忆也独立。 |
| `autoCompactEnabled` | `true` | 接近上下文限制时自动压缩历史，方便继续长任务。压缩是摘要，会损失部分细节。 |
| `fileCheckpointingEnabled` | `true` | 记录内置文件编辑工具产生的检查点，供 `/rewind` 恢复。它不覆盖 Bash 等命令造成的所有文件变化，Git 仍承担版本管理。 |
| `showClearContextOnPlanAccept` | `true` | 在计划确认界面提供清空上下文的选项，由你决定是否采用；不会每次自动清空。 |

相关说明：[自动记忆](https://code.claude.com/docs/en/memory)、
[上下文窗口](https://code.claude.com/docs/en/context-window)、
[检查点](https://code.claude.com/docs/en/checkpointing)。

## 权限、Git 与后台工作

| 设置 | 当前值 | 作用与选择理由 |
| --- | --- | --- |
| `permissions.defaultMode` | `bypassPermissions` | 默认跳过日常工具权限确认，与现有 Codex 的免确认偏好一致；仍受显式 deny、组织策略及上游固定约束限制。 |
| `skipDangerousModePermissionPrompt` | `true` | 记住已选择 bypass 模式的确认，不在每次启动时重复显示风险对话框。CLI 原本会在确认后将它写入 settings；由于本配置只读，改由 Nix 显式声明。它不控制目录信任。 |
| `includeGitInstructions` | `false` | 关闭内置提交/PR 工作流提示以及启动时附带的 Git 状态快照，优先依照仓库的工作流指令。Git 工具仍可正常使用。 |
| `attribution.commit` | 空字符串 | 不自动在提交消息中添加 Claude 署名文本。 |
| `attribution.pr` | 空字符串 | 不自动在 PR 描述中添加 Claude 署名文本。 |
| `attribution.sessionUrl` | `false` | 在官方网页/Remote Control 等适用会话中，也不自动附加会话 URL 到提交或 PR。 |
| `worktree.baseRef` | `head` | 新 worktree 从本地 HEAD 创建，包含本地尚未推送的提交。未提交修改不会因此自动带入。 |
| `worktree.bgIsolation` | `none` | 让自动 bg + attach 的普通会话保持当前工作目录；需要隔离时显式使用 `--worktree`。 |

相关说明：[权限](https://code.claude.com/docs/en/permissions)、
[worktrees](https://code.claude.com/docs/en/worktrees)。

目录信任另存于每个配置目录的可写 `.claude.json`，按项目记录。
Claude Code 对家目录（本机为 `/home/nemo`）只提供本次会话信任，不永久保存，
因此在家目录启动时仍会再次询问。进入具体项目目录后确认一次，才会保存该项目的信任。
本配置不会自动信任目录，也不修改这项上游机制。
见[官方关于家目录信任的说明](https://code.claude.com/docs/en/errors)。

## 更新、反馈与快模式

| 设置 | 当前值 | 作用与选择理由 |
| --- | --- | --- |
| `env.DISABLE_UPDATES` | 字符串 `1` | 禁止 Claude Code 自己更新，包括自动及手动更新入口；版本由 Nix flake input 和锁文件管理。 |
| `feedbackSurveyRate` | `0` | 不显示会话质量反馈问卷。这不是关闭全部遥测的开关。 |
| `fastMode` | `false` | 默认关闭官方快模式，避免无意启用更高成本的模式。它不是 DeepSeek 等第三方模型的通用加速开关。 |
| `fastModePerSessionOptIn` | `true` | 快模式需在每个会话中明确开启，不因上一次会话的选择而默认延续。只在上游支持的模型/账号上有作用。 |

相关说明：[环境变量](https://code.claude.com/docs/en/env-vars)、
[快模式](https://code.claude.com/docs/en/fast-mode)。

## 状态栏

`statusLine.type=command`，命令为 Nix store 中的 `claude-statusline`；
`padding=1`，`refreshInterval=5`。三个入口共用同一程序，按当前 config dir/session
取状态，不调用模型或外部限额接口。

从左到右固定为：model、cwd、branch、diff、status、access、context、5h limit、week limit。
终端较窄时按这个顺序换行，保留全部字段。

| 字段 | 来源与含义 |
| --- | --- |
| model | 官方 payload 的 `model.display_name`，有 `effort.level` 时附加推理等级。 |
| cwd | `workspace.current_dir`；家目录前缀缩写为 `~`。 |
| branch | 本地 Git 分支；detached HEAD 显示短 commit。非 Git 目录为 `-`。 |
| diff | `git diff HEAD --numstat` 的增删行，包含 staged + unstaged 的已跟踪文件，不包含未跟踪文件和二进制行数。不是本会话累计编辑行数。 |
| status | 当前 config dir 的 daemon `list`，按完整 session UUID 匹配，再读取 tempo/state；有工作、空闲、等待、结束等状态。无法取得时为 `N/A`。 |
| access | 增量读取当前 transcript 的 permission-mode/user metadata，显示实际权限模式；bypassPermissions 显示 full access，plan 显示 plan。初始信息尚不可得时为 `N/A`，不把声明的默认模式冒充运行时模式。 |
| context | payload 的 `remaining_percentage`（或由 used percentage 计算），显示剩余百分比。尚无 API usage 时为 `N/A`。 |
| 5h limit | `rate_limits.five_hour.used_percentage` 转为剩余比例；缺失或已过重置时间时为 `N/A`。 |
| week limit | `rate_limits.seven_day` 同理。TCA、dacint 不提供 Claude 订阅额度，不能据此推测其网关余额。 |

官方 statusline JSON 不含通用运行状态或权限模式，所以后两项补读本地运行时元数据。
Git 与 daemon 数据缓存 5 秒；权限读取保存文件偏移，只增量检查 metadata。缓存不包含
prompt、回答或凭据。自定义状态栏会隐藏部分底部快捷键提示，可按 `?` 查看帮助。
见[官方状态栏字段](https://code.claude.com/docs/en/statusline#available-data)。

## 两个 gateway 入口的专用设置

以下只用于 TCA 和 dacint；官方 `claude` 不继承这些 endpoint 或兼容限制。

| 设置 | 当前值 | 作用与选择理由 |
| --- | --- | --- |
| `model` | TCA：`deepseek-v4-flash-local`；dacint：`DeepSeek-V4.1-Flash-1017` | 各入口独立选择默认模型，沿用此前的 provider 选择。 |
| `apiKeyHelper` | 通过绝对路径的 `cat` 读取对应密钥文件 | 让 CLI 在运行时从 sops 解密文件获得凭据；密钥不写进 settings 或 Nix store。 |
| `env.ANTHROPIC_BASE_URL` | 各 provider 的服务根地址 | 路由到对应 Anthropic 兼容接口，由客户端补上 `/v1/messages`。 |
| `env.ANTHROPIC_API_KEY` | 空字符串 | 覆盖 shell 中可能遗留的 API key，交给该入口的 helper 提供凭据。 |
| `env.ANTHROPIC_AUTH_TOKEN` | 空字符串 | 清除可能继承的固定 Bearer token，避免它优先于该入口的 helper。 |
| `env.CLAUDE_CODE_OAUTH_TOKEN` | 空字符串 | 避免继承其他账号的 OAuth token。 |
| `env.CLAUDE_CODE_USE_BEDROCK` | 字符串 `0` | 不使用 Bedrock 路由。 |
| `env.CLAUDE_CODE_USE_VERTEX` | 字符串 `0` | 不使用 Vertex 路由。 |
| `env.CLAUDE_CODE_USE_FOUNDRY` | 字符串 `0` | 不使用 Foundry 路由。 |
| `env.ANTHROPIC_DEFAULT_OPUS_MODEL` | 当前 provider 的默认模型 | 把 `opus` 别名映射到该 provider 的模型 ID；不会把模型变成 Claude Opus。 |
| `env.ANTHROPIC_DEFAULT_SONNET_MODEL` | 当前 provider 的默认模型 | 同样映射 `sonnet` 别名。 |
| `env.ANTHROPIC_DEFAULT_HAIKU_MODEL` | 当前 provider 的默认模型 | 同样映射 `haiku` 别名，包含使用该别名的轻量任务。 |
| `env.CLAUDE_CODE_EFFORT_LEVEL` | `auto` | 省略请求里的 effort 字段，使用服务端默认推理投入，解决 dacint 对 `output_config.effort` 的拒绝；不等于关闭思考。 |
| `env.CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS` | 字符串 `1` | 移除上游实验性 beta 请求头及相关字段，避免 gateway 拒绝 `context_management` 等扩展；依赖这些扩展的能力也会受限。 |

`CLAUDE_CONFIG_DIR` 由启动器设置，用于隔离设置、历史、记忆和插件；工作区的项目文件仍共用。
sops 密钥权限为 0600，只有 trusted 主机解密。普通启动、daemon 和后台 worker 均能使用 helper。
见[环境变量](https://code.claude.com/docs/en/env-vars)、
[`apiKeyHelper`](https://code.claude.com/docs/en/settings-reference#apikeyhelper)。

## Home Manager 开关

- `programs.claude-code.enable = true`：安装并启用 Claude Code。
- `package = claude-launcher`：启动器先确保对应目录的常驻 daemon 就绪，对普通新交互会话执行 bg + attach，再使用
  flake 锁定的 `pkgs.llm-agents.claude-code`；管理命令跳过自动启动。
- `enableMcpIntegration = true`：复用 `programs.mcp.servers` 声明；当前公共 registry 为空，
  开启这项本身不会新增 MCP server。
- 不启用 `mutableSettings`：设置由声明式只读文件部署；会话、登录、记忆等运行时状态仍可写。


## Stop hook

| 设置 | 当前值 | 作用与选择理由 |
| --- | --- | --- |
| `hooks.Stop` | 一组 command hooks | 主会话每轮结束时发送完成通知；不是 SubagentStop。 |
| `hooks.Stop[].hooks[].type` | `command` | 本地命令接收标准输入 JSON，不额外调用模型。 |
| `hooks.Stop[].hooks[].command` | `agent-notify notify claude --agent claude --title Claude完成 --require-transcript` 的绝对路径命令 | 共用现有 Server 酱路由与重试机制；Claude 身份隔离。仅在声明 notify-wecom 的主机追加 `--wecom-relay`，通过原有 relay 推送通知；该通知带独立 reply token，可引用回复投递到同一 Claude 会话。 |
| `hooks.Stop[].hooks[].timeout` | `3` 秒 | 防止通知拖慢 CLI；命令本身把发送放入后台，出错返回 0，不阻塞模型停止。 |

`stop_hook_active=true` 时跳过重复 Stop；没有 transcript_path 时跳过临时会话。
会话普通完成仍会保留原有 terminal bell。完整运行方式和协议见
[接入调查](claude-code.md)。
