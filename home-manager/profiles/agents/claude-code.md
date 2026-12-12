# Claude Code 入口与企业微信接入调查

调查日期：2026-11-07。仓库锁定的 `llm-agents.claude-code` 为 **2.1.318**；
已用该二进制的 `--help`、`daemon --help`、`agents --help` 核对本地能力。

## Provider 入口

| 命令 | 配置、会话和插件目录 | 设置来源 |
| --- | --- | --- |
| `claude` | `~/.claude-anthropic` | Home Manager 的上游 Claude Code 模块 |
| `claude-tca` | `~/.claude-tca` | `claude-code.nix` 的 tca 声明 |
| `claude-dacint` | `~/.claude-dacint` | `claude-code.nix` 的 dacint 声明 |

官方入口使用显式目录 `~/.claude-anthropic`，与 Codex 官方入口固定使用
`~/.codex-openai` 的做法一致：共享的 `~/.claude` 不再是任何入口的默认目录。
`programs.claude-code.configDir` 设为该路径后，上游模块把 `settings.json`、
`CLAUDE.md` 和主题文件写进这里，并自动导出 `CLAUDE_CONFIG_DIR`；
`claude` 启动器另外显式传入 `--config-dir`，不依赖环境变量回退。

activation 只维护声明中的文件，不迁移旧目录。旧 `~/.claude` 中的
`projects/` transcripts、`sessions/`、`plugins/`、`.claude.json` 需要手动复制到
`~/.claude-anthropic`；原先由 Home Manager 生成的 `CLAUDE.md`、`settings.json`、
`themes/` 三个 symlink 在切换后不再指向 store，可以直接删除。Claude Code
仍会无条件读取旧路径下的 `~/.claude/CLAUDE.md`，保留它会让每个会话重复获得
同一份全局指令，因此迁移完成后应移除该文件或整个旧目录。
旧 `~/.claude` daemon 也需要单独停止：`claude-daemon --config-dir ~/.claude stop`。

三个入口都由同一个 launcher 生成函数创建，各自直接传入固定 `--config-dir`，
provider 入口先检查密钥，不再经过官方入口。启动器确保
本目录 daemon 常驻，交互式新会话自动 `--bg` 后按返回 ID `attach`，不依赖 CCSwitch。
官方文档明确支持通过这个变量并行使用多个配置目录，见
[环境变量](https://code.claude.com/docs/en/env-vars)。项目级配置仍按上游规则加载。
目前公共 MCP registry 为空；额外目录共享 `my.agents.skills` 声明的技能，
不会自动复制官方目录的个人插件、私有 skills 或登录。
macOS 的凭据另受系统 Keychain 管理，不应把目录隔离理解为所有凭据存储的物理隔离。

用户已确认 TCA 和 dacint 均支持 Anthropic API。初始凭据从本机现有 Codex
provider 配置迁入独立的 sops 文件；默认模型分别为 `deepseek-v4-flash-local`、
`DeepSeek-V4.1-Flash-1017`。TCA 使用其 Anthropic 模型 ID，而非 Responses 路由的
`deepseek-v4-flash-local-openai`。三个模型别名也映射到各自默认模型。
Claude 的 `ANTHROPIC_BASE_URL` 使用服务根地址，由客户端添加 `/v1/messages`。
后续模型、地址和普通设置在 [claude-code.nix](claude-code.nix) 中修改；
公共设置继承 `programs.claude-code.settings`，provider 设置覆盖其中的对应字段。

`settings.json` 是 Home Manager 管理的 Nix store 只读文件，其中没有密钥。
两个 `secrets/trusted/claude-code-<provider>.json` 文件只保留 `api-key` 字段，
由 sops 在 trusted 主机上解密为 `~/.config/claude-code/<provider>-api-key`，
权限为 0600。设置中的官方
[`apiKeyHelper`](https://code.claude.com/docs/en/settings-reference#apikeyhelper)
通过绝对路径的 `cat` 命令读取密钥，凭据不会进入 Nix store 或设置文件的 `env`。
普通启动、daemon、后台 worker 都通过所属目录的设置读取 provider 和 helper。

这里不启用 Home Manager 的 `mutableSettings` 合并机制。这个选项控制 Home Manager
如何部署文件，并不表示 Claude Code 不会尝试写入设置；使用只读声明时，
`/config` 等操作不能持久修改该文件，普通设置应在 Nix 中修改后重新激活。
会话及其他运行时状态仍由 Claude Code 保存。Stop hook 复用现有通知路由，见下文。

从旧版整份 sops 设置迁移时，Home Manager 不会通过 `-b` 自动备份外部 symlink。
首次激活前应确认旧 `settings.json` 指向
`~/.config/sops-nix/secrets/file/claude-code-<provider>`，保留需要的普通偏好后移除
该旧链接，再运行 `hms`。本机已完成迁移；普通偏好备份为各目录中的
`settings.before-sops-split.json`，其中没有密钥。

当前 CCSwitch 仍供 `codex-ccswitch` 使用；它的移除属于现有 Codex provider
迁移，不能因为新增 Claude 入口就删除。两条 Claude 入口已不依赖它。

### 本机调用验证

两家 `/v1/models` 均能返回模型列表。dacint 的最小 Messages 请求及流式请求
均能成功，但 Claude Code 2.1.318 的完整请求返回
`400 unsupported_messages_request`。后续逐字段测试确认 `output_config.effort` 和
`context_management` 均会触发该错误。关闭 experimental betas 后，Claude Code
仍会发送非 beta 的 effort；再将 `CLAUDE_CODE_EFFORT_LEVEL` 设为 `auto` 才会省略它。
捕获实际请求后只删除 `output_config`，已验证可获得完整 SSE 响应。
当前 gateway 设置采用上述官方兼容开关，实际运行 `claude-dacint -p`
已成功返回 `OK`。

TCA 的 `deepseek-v4-flash-local` 存在于模型列表，但实际请求返回上游本地后端
连接失败；CLI 的对应测试在 60 秒超时。保留现有模型选择，未擅自切到其他计费模型。
两个入口均已安装并能输出版本，sops 解密和配置检查已通过；TCA 后端的连接问题
不属于 Nix 配置检查能够覆盖的范围。

## 日常使用设置

公共设置依据 [settings schema](https://json.schemastore.org/claude-code-settings.json)
和当前版本的官方字段说明配置，三个入口共用：

- 界面：Catppuccin Mocha 原生自定义主题、fullscreen 渲染、代码高亮、精确滚动，
  隐藏 spinner tips。主题复用仓库锁定的 Catppuccin palette，不增加插件。
- 输入与输出：简体中文回复、普通编辑键位、终端内 diff；`Ctrl+G` 打开外部编辑器时
  附上上一条回答，`@` 文件选择遵守 gitignore，关闭 emoji 自动替换。
- 会话：保留 180 天，开启自动记忆、上下文压缩与文件检查点，计划确认时提供清空上下文选项。
- 提醒：显示耗时、终端进度和离开后的会话摘要，通过 terminal bell 提醒；
  状态栏依次显示模型、目录、Git 分支、工作区 diff、状态、权限、剩余上下文与 5h/周额度；
  缺失的额度数据明确显示 N/A。
- 工作流：默认 bypassPermissions，与现有 Codex 的免确认偏好一致；仓库决定 Git 工作流，
  不添加提交或 PR 署名。新 worktree 从本地 HEAD 创建；普通自动后台化会话保持当前目录，显式 `--worktree` 才请求隔离。
- 工具：自动连接已有 IDE，扩展安装与 Claude Code 更新由 Nix 管理；`!` 命令只记录结果，
  不自动触发模型回答。fast mode 每次会话单独开启，不显示反馈问卷。

每个字段的当前值、作用、选择理由与适用范围见
[设置逐项说明](claude-code-settings.md)。

## 全局指令

与具体 agent 无关的全局指令统一声明在 `my.agents.context`，公共内容来自
[AGENTS.md](AGENTS.md)；本 profile 把它渲染成每个配置目录的全局 `CLAUDE.md`：
官方目录 `~/.claude-anthropic` 交给上游 `programs.claude-code.context`，
各 provider home 由本文件直接写入同样的文本。provider home 不会读取官方目录，
因此必须各有一份；同一段文本不要在 `programs.claude-code.context` 和 `home.file`
里重复定义，`text` 按行合并会把内容拼接两遍。

`CLAUDE_CONFIG_DIR` 同时隔离各入口的 `projects/` transcripts、全局 `CLAUDE.md`
和自动记忆，并不是只有设置文件不同。同一工作目录的文件、项目级 `CLAUDE.md`
和 `.claude/` 仍然共用；这些共用文件不会自动合并会话历史。

两个 gateway 入口额外设置 `CLAUDE_CODE_EFFORT_LEVEL=auto` 和
`CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS=1`，省略不兼容的 effort 和 context 扩展。
官方入口保留原生模型能力。

## Daemon 存在，但不等于 Codex app-server

官方 [agent view](https://code.claude.com/docs/en/agent-view) 文档和本地 CLI 均提供：

```sh
claude-tca --bg "检查项目中的构建问题"
claude-tca agents --json --all
claude-tca attach <job-id>
claude-tca logs <job-id>
claude-tca daemon status
```

后台会话由本地 supervisor 托管，能脱离终端运行并重新 attach。虽然
`daemon --help` 说按需 daemon 最后一个客户端断开会退出，本版本的
`daemon run` 默认使用 `foreground` origin，只有 `transient` origin 才会空闲退出。
这一区别已用隔离配置目录实测，并核对锁文件及运行行为。

现在三个入口都会在启动会话前运行 `claude-daemon ... launch`：

- 每个配置目录一个 supervisor；文件锁串行化并发启动，原生锁进一步避免重复实例。
- 使用锁定二进制执行 `daemon run`，脱离终端、关闭 stdin，日志为
  `<config-dir>/daemon/launcher.log`（0600）。终端关闭不会结束它。
- 遇到原生 transient daemon 时，通过原生 foreground 启动过程执行 yield 接管；
  不杀正在运行的 worker。已存在的 foreground/service daemon 直接复用。
- 启动时核对 CLI 版本、协议及就绪状态；版本不符报错，需显式停止旧 daemon。
- `--help`、`--version`、`daemon`、`auth`、安装与更新管理命令跳过自动启动。
- 这是按需启动后持续运行的进程，不是开机服务或崩溃后自动拉起服务；
  意外退出后，下次启动 Claude 会重新建立。

```sh
claude-forall --version
claude-forall daemon status
claude-dacint daemon stop --any --keep-workers
claude-daemon --config-dir ~/.claude-dacint status
claude-daemon --config-dir ~/.claude-anthropic status
claude-list-sessions --stdout
```

### 自动 bg + attach

直接运行 `claude`、`claude-dacint`、`claude-tca`，或带普通初始提示词及
`--model`、`--name`、`--settings` 等明确参数，会先创建后台会话，再立即 attach。
空白会话也支持；不会为了启动它而发送伪造提示词。
后台化命令通过 PTY 保持原生目录信任确认，启动器不自动信任任何目录。
成功后解析该命令唯一的 `backgrounded · <id>` 结果，并向 daemon 验证 ID；
结果不明确就报错，不猜测“最近会话”，也不重新投递。

- 仅在 stdin 和 stdout 均为终端时自动转换；管道、`-p`、管理子命令和显式
  `--bg` 保持原生行为。显式 `claude --bg` 创建后不会自动 attach。
- `--continue`、`--resume`、`--session-id`、可选值/可变长及未知参数暂交给原生 CLI，
  不自动转换，避免恢复过程意外 fork、忽略显式 UUID 或错误解析提示词。
  已有后台会话使用 `claude-dacint attach <id>` 接回。
- 临时禁用转换：`CLAUDE_CODE_AUTO_ATTACH=0 claude-dacint`，仍会确保 daemon 常驻。
- `worktree.bgIsolation=none` 让普通启动保持当前工作目录；需要隔离时显式使用
  `--worktree`，这个可选参数也由原生 CLI 处理。停止 attach 客户端或关闭终端
  不会终止 daemon 托管的 worker；再次 attach 可接回。

`claude-forall` 按 anthropic、dacint、tca 顺序执行同一组参数。某个入口失败仍继续，
最终返回 1；无参数返回 2。`claude-list-sessions` 汇总三个目录的历史 transcripts，
显示 provider、session UUID、cwd、标题，按最近时间排序，跳过 subagents；
默认使用 `$EDITOR` 打开临时列表，`--stdout` 直接输出。它不修改或删除会话。
恢复时必须用对应入口：`claude-dacint --resume <UUID>`。
目录注册表为 `~/.config/claude-code/homes.json`。

## 本地通信协议：2.1.318 / proto 1

以下来自已安装二进制的行为验证及协议分支核对，不是 Anthropic 承诺兼容的公开 API。
升级必须重新验证；CLI helper 实现生命周期管理，relay adapter 实现投递与 transcript 跟随，
均不把这些私有接口视为稳定公开 API。

| 项目 | 协议事实 |
| --- | --- |
| 传输 | Unix stream socket；每条 JSON 以换行结束。通常一个连接一问一答；不是 JSON-RPC，也不是 WebSocket。 |
| 地址 | `/tmp/cc-daemon-<uid>/<hash>/control.sock`，hash 是绝对配置目录字符串的 SHA256 前 8 位；使用路径规范化，不解析 symlink。 |
| 版本 | 请求携带 `"proto":1`；`ping` 返回 `version`、`proto`、`carriedPromptsFormat`。版本不匹配可能返回 `EPROTO`。 |
| 访问控制 | socket 目录 0700，并核对本机用户；`dispatch`、`reply`、`attach` 等另外检查 `<config-dir>/daemon/control.key`（0600）。不要把密钥写入文档、日志或 relay token。 |
| 常用响应 | `{"ok":true,"op":"list","jobs":[...]}`，或 `{"ok":false,"code":"EAUTH","error":"..."}`。 |
| 保活 | `lease` 的连接保持打开；`foreground` 本身不依赖 lease。`shutdown` 可带 `reapWorkers:false` 保留 worker。 |

消息示例（仅展示协议，不含真实凭据）：

```json
{"proto":1,"op":"ping"}
{"proto":1,"op":"list"}
{"proto":1,"op":"has","short":"1234abcd"}
{"proto":1,"op":"reply","short":"1234abcd","text":"继续检查测试","nextTurn":true,"auth":"<control.key>"}
{"proto":1,"op":"subscribe","short":"1234abcd","tail":200}
```

- `list` 返回 daemon 管理的 jobs，含 `short`（8 位十六进制 job ID）、完整
  `sessionId`、cwd、版本、运行状态、socket 信息等。历史会话列表需要另读 transcripts。
- `dispatch` 带 `auth`、`timeoutMs` 和 `d`。`d` 包含 proto、short、sessionId、
  createdAt、source、cwd、launch、env、isolation；launch 支持 prompt、resume、exec。
  `await-ack` 可以按 short/nonce 等待启动确认。这不是模型完成确认。
- `reply` 的 `nextTurn:true` 用于下一轮投递，并要求 worker 与 daemon 同版本。
  返回 ok 表示当前投递被接受，没有客户端幂等键或持久、恰好一次执行保证。
  普通 reply 可能走 rendezvous，也可能退回 PTY 注入，不能直接称为可靠的 steer。
  常见失败包括 `EAUTH`、`ENOJOB`、`ERESPAWNING`、`ENOREPLY`、`ESKEW`。
- `subscribe` 是持续的 JSONL：先 `snapshot`（record、streamTail），随后 `stream`
  （line 是 transcript JSON 字符串）、`state`（patch）及 `settled`（outcome）。
  **settled 表示 worker 进程结束，不是每轮模型完成**；tail 是有限回放，
  没有 Codex 那样的持久事件 cursor，重连需结合 transcript 去重及补读。
- `attach` 验证 auth/终端尺寸后切换为 PTY 原始字节，不能当结构化模型输出解析。
- 另有 `resize`、`kill`、`permission-response`、`respawn-stale` 等内部操作。

已在临时目录验证 ping、list、无密钥 reply 的 EAUTH、transient 到 foreground 接管、
并发启动复用以及启动器退出后 daemon 继续存活。没有向真实模型或企业微信发送测试消息。

## Stop 通知与 relay 的当前集成

三个目录的 `hooks.Stop` 调用 `agent-notify notify claude --agent claude`，
沿用默认 `me` 路由及 Server 酱重试队列；仅有 transcript 的正式会话触发，
`stop_hook_active=true` 的重复 Stop 跳过，超时 3 秒，通知错误不阻塞会话。
该 hook 只处理主会话 Stop，不对每个 SubagentStop 重复提醒。

在声明 `notify-wecom` 的主机（目前 dt-w01），同一 hook 写入 relay outbox。
relay 保留正文、目录、分片和逐片确认，并为每条 Claude 通知生成独立的 reply token，
记录配置目录和 session UUID。Claude 路由身份包含配置目录 hash 及 session UUID；
收到 Claude 通知后清除该收件人之前的无引用回复回退，避免误发给旧任务。
通知生产与重试沿用现有模型，不额外承诺恰好一次发送。

## 双向投递

relay 通过 `--claude-home` 接收全部 Claude 配置目录（由只读选项
`my.claude.home-directories` 生成，来自 [claude-code.nix](claude-code.nix) 的
官方与 provider home 列表）。引用通知回复时：

1. 用 `list` 按完整 session UUID 解析 8 位 job id；不用 UUID 前 8 位猜测，
   多个匹配直接拒绝。
2. 投递前记录 transcript 路径和当前大小，避免漏掉随后写入的 prompt。
3. 持久化 `submitting`，调用 `reply nextTurn:true`，成功后记 `accepted`。
4. 轮询 transcript：只有注入文本作为 prompt 条目出现后才开始收集 assistant 文本，
   遇到 `turn_duration` 结束；忽略 sidechain。`queue-operation` enqueue 不算开始信号，
   因为写入它时上一轮可能仍在运行，那样会让上一轮的结束标记关闭本轮并把它剩余的
   输出当成本条消息的回答。压缩摘要会逐字引用旧 prompt，工具结果也记为 `user`，
   两者都不能触发关联。每次投递附加独立随机标记，跟随器按标记关联，
   相同文字的排队回复也不会串轮；读取到本轮结束即停止，不拼接后续轮次。

解析与发送分成两步，所以发送前的失败记为可重试的 `failed`，不会变成
`unknown`。同一会话的两条回复只在提交阶段串行；第一条继续跟随 transcript。
`ESTARTING`、`ENOREPLY` 会重试，`ERESPAWNING` 等待更久（CLI 升级可能较慢）。
Claude 不支持 `/steer`，会明确拒绝；直接发送消息等同 `/queue`。
普通 TUI 会话需先成为 daemon worker（默认启动器已自动 bg + attach）。

## 已实现范围与边界

早期方案中的五条约束均已落地：按完整 sessionId 解析、提交前持久化状态、
以 transcript 而非 settled 判断轮次完成、只操作 daemon 托管会话、拒绝 `/steer`。
跟随上限为 1 小时；超时且有已收集输出时以 `status=timeout` 封口，没有任何输出时
提示“本轮尚未结束”，两种情况都不重放消息。仍未提供的能力与 Codex 相同的限制一致：
daemon 的 `reply` 只确认投递，不保证 turn 被接受；`nextTurn` 要求 worker 与 daemon
版本一致；transcript 被截断或替换时停止进度跟随，不回放旧内容，也不重新发送
已确认/结果未知的消息；完成通知仍由 Stop hook 独立投递。没有持久事件 cursor。

公开替代方案包括 [Agent SDK](https://code.claude.com/docs/en/agent-sdk/python)
（由 relay 持有进程），以及 [MCP Channels](https://code.claude.com/docs/en/channels-reference)
（向已加载 channel 的会话发送消息）。两者也不自动提供现有 Codex 的持久队列、
精确 turn 关联和完成去重保证。Channels 的认证要求也不能假定第三方 gateway 满足。


## Daemon 日常管理（2026-11-08 复核）

每个 config dir 拥有自己的 supervisor、控制 socket、控制密钥和 worker 列表。
普通新交互会话的路径是：固定 config dir → 检查版本和 proto → 必要时启动/复用
foreground-origin supervisor → 原生 `--bg` 创建 worker → 用本次返回的 job ID `attach`。
常驻的是 supervisor；attach 接入具体 worker，不能把二者视为同一个对象。

以下命令由本仓库启动器实现，补足 2.1.318 中未安装原生 systemd/launchd service 时
`daemon start/restart` 不好用的问题。`daemon run/logs` 等高级子命令仍交给原生 CLI。

```sh
claude-dacint daemon status                # 当前目录、PID、版本、origin、活跃 worker 数
claude-dacint daemon start                 # 幂等启动，已有实例直接复用
claude-dacint daemon restart               # 快速交接，保留 worker
claude-dacint daemon stop                  # 只停 supervisor，保留原生短暂 orphan 宽限
claude-dacint daemon stop --kill-workers   # 同时终止 worker，进行中的任务会被中断
claude-dacint attach <job-id>              # 重启后接回某个会话
claude-forall daemon status                # 查询全部 provider
claude-forall daemon restart               # 逐个重启，各自独立
```

通用入口等价用法：`claude-daemon --config-dir ~/.claude-dacint restart`。
包包装器固定提供原生 Claude 路径，避免它误调回官方入口导致 config dir 被覆盖。
停止、启动、重启共用每目录的文件锁；重启先等待旧控制端退出，再启动并等待新实例
完成 adoption。原生集成测试验证 supervisor PID 改变，而 worker PID、job ID 均不变。
这不会自动强制升级正在忙的 worker；CLI 版本更新后仍须按上游规则处理 worker 版本。

关闭终端或 detach 可以保留后台任务。原生 attach 支持 `Ctrl+Z` 回 shell，或在空输入
处按左箭头回 agent view；`Ctrl+C` 则可能中断生成，不能当作无副作用 detach。
`Ctrl+D`、`/exit` 等直接交给 worker 的退出操作也不能承诺只关闭客户端。

两项原生限制需要保留：

- **仅停 supervisor 不等于让 worker 永久脱管运行。** 官方文档说明，在 macOS/Linux
  上，worker 通常会在无 supervisor 约一分钟后停止。`restart` 在宽限内完成接管；
  若要长时间关闭一切，应使用 `stop --kill-workers`，历史仍保存在磁盘。
- 未 attach 且闲置约一小时的 worker 可能被回收，置顶可阻止回收。持久 supervisor
  不等于所有会话进程永不退出；旧会话需通过原生 attach 恢复。relay 目前仅投递
  已被 daemon 托管且接收消息的 worker，拒绝把失败恢复改成盲目复制或重复发送。

依据：[原生 supervisor 生命周期](https://code.claude.com/docs/en/agent-view#the-supervisor-process)、
[停机宽限](https://code.claude.com/docs/en/agent-view#keep-sessions-running-after-the-supervisor-stops)。
