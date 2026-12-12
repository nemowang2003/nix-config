# Home Manager 私有选项导航

这里的 `my.*` 是 Home Manager 模块选项，使用时写入模块的配置，而非
`self` 下的 flake 输出。模块由 [home-manager/default.nix](../default.nix)
自动加载；共享使用方式通常写在 [profiles/](../profiles/) 中，主机选择
与覆盖写在 [hosts/](../../hosts/) 中。

本文记录选项组的职责和入口。完整字段、类型、默认值及具体约束以对应
模块的 `mkOption.description` 和配置代码为准。

| 选项组 | 定义位置 | 职责与主要使用者 |
| --- | --- | --- |
| `my.agents` | [agents.nix](agents.nix) | `context` 汇总公共全局指令，`context-text` 是渲染结果；`skills` 按名称登记公共技能目录。各 agent 集成负责分发到自己的指令与技能位置，包括独立 home。由 [agents profile](../profiles/agents/default.nix) 声明公共内容，主机可追加。 |
| `my.codex` | [codex.nix](codex.nix) | 包装上游 `programs.codex`，生成独立的官方与可扩展的额外 home，组合 instructions，并在 activation 时通过 Home Manager `mkImpureConfigMerger` 合并可写配置；由 [Codex profile](../profiles/agents/codex/default.nix) 和主机覆盖使用。 |
| `my.claude` | [claude.nix](claude.nix) | `home-directories` 列出所有 Claude 配置目录（官方与各 provider home），供 dt-w01 relay 的 `--claude-home` 使用；由 [Claude Code profile](../profiles/agents/claude-code.nix) 登记。 |
| `my.secrets` | [secrets.nix](secrets.nix) | `files` 登记整文件或 keyed secret 的来源和落地路径。模块还自动 materialize 可用的分组 env 文件，供 zsh 导出环境变量。 |

## 全局 agent 指令

`my.agents.context` 保存与具体 agent 无关的全局指令，按顺序组合成只读的
`my.agents.context-text`。它不直接写任何文件；每个 agent 模块负责把它渲染到
自己的全局指令位置：

| Agent | 落点 | 实现 |
| --- | --- | --- |
| Codex | 每个 `CODEX_HOME` 的 `AGENTS.md` | [codex.nix](codex.nix) 先放共享内容，再追加 `my.codex.contexts` |
| Claude Code | 每个配置目录的 `CLAUDE.md` | [claude-code.nix](../profiles/agents/claude-code.nix) 写官方目录与各 provider home |
| Antigravity | `~/.gemini/config/AGENTS.md` | [Antigravity profile](../profiles/agents/antigravity/default.nix) 写入共享内容 |

公共内容放在 [profiles/agents/AGENTS.md](../profiles/agents/AGENTS.md)，由
[profiles/agents/default.nix](../profiles/agents/default.nix) 声明。主机可以用
`lib.mkAfter` 追加自己的段落：

```nix
{lib, ...}: {
  my.agents.context = lib.mkAfter [
    ''
      ## Host-specific notes
    ''
  ];
}
```

新增 agent 集成时，同样要把 `my.agents.context-text` 写进该 agent 的全局指令文件，
并在上表登记；只把内容写进某个 agent 自己的选项不算接入。agent 特有的补充应留在
该 agent 的选项里（例如 `my.codex.contexts`），不要放进共享列表。

## 公共 agent skills

`my.agents.skills` 按名称登记包含 `SKILL.md` 的完整目录，保留 references、
assets 和可选的 agent 元数据。公共技能位于
[profiles/agents/skills/](../profiles/agents/skills/)，由 agents profile 登记。
主机或其他模块可以按名称追加或用 `lib.mkForce` 替换来源：

```nix
{
  my.agents.skills.example = ./skills/example;
}
```

| Agent | 落点 | 实现 |
| --- | --- | --- |
| Codex | 每个 `CODEX_HOME` 的 `skills/<name>` | [codex.nix](codex.nix) 合入 `my.codex.skills`，复用官方与额外 home 的分发 |
| Claude Code | 官方和各 provider 配置目录的 `skills/<name>` | [claude-code.nix](../profiles/agents/claude-code.nix) 转发到上游并分发到 provider homes |
| Antigravity | `~/.gemini/config/skills/<name>` | [Antigravity profile](../profiles/agents/antigravity/default.nix) 分发公共技能，Crosshome 技能随插件部署 |

新增 agent 集成时，同时接入公共 context 和 skills。agent 专用技能继续使用
`my.codex.skills` 或对应的 `programs.<agent>.skills`，以属性集追加，避免整目录
路径与公共属性集无法合并。Claude 的 provider homes 只复制公共技能，官方目录
的私有技能和运行时插件仍由各 home 独立管理。技能描述是发现入口，不把全文塞进
全局 instructions；技能使用当前 agent 的加载和委派工具，不依赖特定模型。

公共目录保留原有 `pro-brief`、`python-project-flake`，并加入调试
`diagnosing-bugs`、独立审查 `code-review`、会话复盘 `retro`、指令维护
`writing-for-agents`、交接 `handoff`、领域语言 `domain-modeling`、测试先行
`tdd` 和按依赖组织实现 `implement-spec`。后八项由 Matt Pocock 的 skills
适配而来，各自保留固定版本的来源链接和 MIT 许可证。适配版使用本地验收条件，
无需预设 issue tracker；不强加确认门槛，提交与集成遵循当前仓库规则。

Codex 专用的 [`astra-orchestrator`](../profiles/agents/codex/skills/astra-orchestrator/SKILL.md)
通过 `my.codex.skills` 分发到各 Codex home。其 `agents/openai.yaml` 设置
`allow_implicit_invocation = false`，只在用户显式调用时加载，不改变日常默认
模型和全局子代理设置。这里不是 `skills.config.enabled = false`，后者会禁用技能。
用户先选择 Astra，再输入 `$astra-orchestrator <任务>`；例如启动新会话：

```sh
codex -m gpt-6-astra -c agents.enabled=true '$astra-orchestrator 实现已确认的需求'
```

也可用 `codex-wcy` 等同类入口。技能不能自动切换主模型，账号与 provider 需要
实际支持所选模型。Astra 负责规划、验收和集成，代码交给显式选择的子模型；
默认 Sol 6.1 medium，小而明确的任务可用 low、Luna 或 Terra。它主要减少昂贵
模型的执行用量，多代理的总 token 数仍可能因交接和返工增加。

## Antigravity CLI

[Antigravity profile](../profiles/agents/antigravity/default.nix) 通过上游
`programs.antigravity-cli`（`mutableSettings = true`）将默认模式和审批策略合入
`~/.gemini/antigravity-cli/settings.json`，保留工作区信任、权限规则和其他设置。
默认接受工作区编辑、自动放行未被规则覆盖的工具调用，并自动通过产物审查。
允许访问工作区外的文件，终端沙箱关闭。
在 `agy` 内输入 `/resume` 打开历史会话选择器，按 `Ctrl+F` 切换工作区分组。

## acpx 跨代理委派

[acpx profile](../profiles/agents/acpx.nix) 安装 `acpx`，并为所有声明的 Codex
homes、Claude 配置目录和 Antigravity CLI 生成稳定路径的 ACP 包装命令
（`acp-codex-*`、`acp-claude-*`、`acp-agy`），登记到 `~/.acpx/config.json`
（`ttl = 30`，空闲 30 秒自动释放队列进程与会话锁）。配合显式共享技能 `acpx`
（`allow_implicit_invocation = false` / `disable-model-invocation: true`），
仅在用户手动调用时跨异构代理委派。

## Codex 的可写配置

`my.codex` 镜像上游的主要配置选项。`contexts` 接受文本或文件路径，
在 `my.agents.context-text` 之后追加，组合后交给上游生成 instructions；
`custom-instructions` 是 `context` 的兼容入口。Codex 特有的补充放这里，
与其它 agent 共用的内容放 `my.agents.context`。

每台主机生成 `~/.codex-openai`、`~/.codex-ccswitch` 和 `~/.codex-wcy`。
官方 `codex` 启动器固定设置 `CODEX_HOME=~/.codex-openai`，保留同一包的补全与辅助程序。
`my.codex.settings` 等顶层声明默认写入官方 home，并作为额外 home 的公共声明来源。
activation 只维护声明的配置，不检查、猜测或迁移旧 home，也不搬动旧 profile。
已有 home 的迁移由用户先手动运行
`codex-home-migrate`（来自独立仓库 `nemowang2003/agent-tools`），明确指定源与目标。
该工具只通过 `nix run .#codex-home-migrate` 使用，不安装进 Home Manager 或 devshell PATH。

新增 home 只需声明 `my.codex.homes.<名称> = {};`，即生成 `codex-<名称>` 命令，
固定设置 `CODEX_HOME=~/.codex-<名称>` 后调用原始 Codex 二进制，并复用 `codex` 的 zsh 补全。
名称使用小写字母、数字和连字符；`openai` 保留给官方 home。
`reserved-home-names` 还保留 `forall`、`list-sessions`、`notify` 等
PATH 中辅助命令的后缀；新增辅助命令时扩展此列表，避免覆盖启动器。
`agent-notify` 保留在 PATH 中，方便使用 `pick`、`route`、`cleanup` 等手动操作。
`agent-wecom-relay` 仅通过 Nix store 绝对路径引用，`codex-home-migrate` 仅供手动
通过 `nix run` 运行，二者不安装进 PATH，也不占用 home 名称。
每个额外 home 继承声明的 instructions、skills、rules、MCP、配置与普通 profiles。
共享配置启用 `codex-crosshome-subagent` MCP（来自 `nemowang2003/agent-tools` 的 `codex-worker-mcp`），
通过 `omit_tools_from = ["direct"]` 延迟加载工具，保留 tool-search 与 Code Mode 的发现入口。
用户用 `$codex-crosshome-subagent` 显式调用技能，主代理据此跨 home 委派、等待和追问。
上下文收益需要模型支持延迟发现；不支持的模型可能内联 Code Mode 声明。
这降低预加载开销，不承诺零上下文，也不把调用规则当作安全授权边界。
后端列表来自 `my.codex.home-directories`，新 home 自动进入列表。
`codex-worker-mcp` 安装进 PATH，`worker-mcp` 因此保留为 home 名称。
共享配置只登记 `codex-crosshome-subagent`；内部 package 与持久化状态目录保留原名，activation 同时移除旧 `mcp_servers.codex-worker` 和已废弃的 agent LSP MCP 条目。
认证、session、运行时模型选择和自行安装的 plugins/skills 各自独立，不复制其他 home 的运行时文件。
WCY 仅声明空 home，使用公共配置与默认 OpenAI provider。
`codex-ccswitch` 使用 `~/.codex-ccswitch`，由 `llm-agents` 的 `cc-switch-cli`
管理 provider、模型和认证。安装的 `cc-switch` 启动器也固定设置这个 `CODEX_HOME`，
例如 `cc-switch --app codex provider list`；切换后运行 `codex-ccswitch`。
此 home 不声明 provider、模型或 model catalog，也不继承旧字段清理，避免 activation
覆盖 CCSwitch 的配置。

`codex-forall` 按官方 home、额外 home 名称排序的顺序调用各启动器，原样传递参数，
并复用 Codex 的 zsh 补全。每个命令执行一次，某个失败后仍执行其余命令；
全部成功返回 0，否则返回 1；不带参数显示用法并返回 2。例如：

```sh
codex-forall app-server daemon stop
codex-forall app-server daemon update --from-cli --yes
```

更新命令会替换各 home 的 daemon 包并可能打断正在执行的任务；activation 不自动运行这些命令。

`homes.<名称>.settings` 与公共声明合并；`homes.<名称>.removed-paths` 在合并后移除指定字段，
默认继承顶层 `removed-paths`。
`homes.<名称>.excluded-settings` 仅从生成的声明中排除字段，保留磁盘上的运行时值，
适合交给外部工具管理的配置；CCSwitch home 用它排除 provider、模型及 model catalog。
`hooks-for-home` 接受额外 home 的绝对路径并生成 hooks，默认返回顶层 `hooks`；
也可以用 `homes.<名称>.hooks` 单独覆盖。共享 [Codex profile](../profiles/agents/codex/default.nix)
为各 home 的 Stop hooks 传递各自的 `--codex-home`，通知和企业微信回复可据此定位 daemon。

所有 home 都使用显式名称，是为了避免在 `$HOME` 运行其他 home 时，把另一份
`~/.codex` 全局配置识别为 project-local 配置。Codex 0.162.1 只跳过与当前
`CODEX_HOME` 相同的 `.codex`；受信任的项目层仍可覆盖模型设置并发现 hooks。
因此迁移后应让旧 `~/.codex` 不再承载全局配置，也不保留兼容 symlink。
详细原因、版本化源码与迁移工具的适用范围见 `nemowang2003/agent-tools` 中
`packages/codex-home-migrate/README.md`。

主 TOML 与 profile TOML 在 activation 时逐字段合并，保留声明中未提及的
运行时数据；删除声明不会自动清除已有字段。`removed-paths`、
`homes.<名称>.removed-paths`、`profile-removed-paths` 分别清理官方配置、额外 home 配置和
普通 profile 的旧路径。旧 profile 的模型偏好和历史如何迁移，也由用户手动决定。

只读 `home-directories` 列出所有 home 的绝对路径。session 列表与 dt-w01 relay
自动使用该列表；通知工具与补全每次调用都读取由它生成的
`$XDG_CONFIG_HOME/agent-notify/homes.json`，所以旧 shell 中的环境变量不会漏掉新增 home。
没有此清单时，独立运行的通知工具回退到 `AGENT_NOTIFY_HOMES`，最后才是单个
`CODEX_HOME`（默认 `.codex-openai`）；不再猜测固定的 home 路径。
清单或数据库无法读取时，`cleanup` 保留已有路由，避免误删。
`agent-notify pick` 的会话列表显示 UUID、所属 home、cwd 和标题；
标题与 cwd 中的换行、制表符折叠为空格，路由仍按全局唯一 thread UUID 保存。
手动复制同一 UUID 到多个 home 会共享通知路由，relay 会拒绝旧 token 的歧义查询。

通知 hook 可用 `agent-notify notify codex --title CLI完成 --route xyz`
指定未绑定会话的收件人；
会话保存的 `profile` 优先于 `--route`，后者默认为 `me`，不会写入会话路由状态。

CLI Stop hook 使用 `notify codex --title CLI完成 --codex-home <home>`，
ServerChan 标题为 `codex@<hostname>`，企业微信标题为 `<hostname> CLI完成`。
桌面端分别使用 `chatgpt-desktop@<hostname>` 和 `<hostname> ChatGPT Desktop完成`。
hostname 由运行通知工具的主机取得，`--title` 仅控制企业微信标题部分。

dt-w01 relay 还显式登记 Windows 原生桌面 home，其 Stop hook 按
[独立 hook 配置说明](../../hosts/dt-w01/windows/codex/README.md) 手动复制，不进入 activation。
该 home 不加入 Linux `home-directories`；回复通过 Windows 原生队列提交，
完成结果由 Stop hook 通知，不提供企业微信实时过程流。

`codex-list-sessions` 是读取同一清单的可执行命令，聚合所有 home，按 home 分组并显示
目录、UUID、标题，默认交给 `$EDITOR` 查看，`--stdout` 输出到标准输出。
从旧 alias 升级后，需要重新打开 shell，或执行一次 `unalias codex-list-sessions`。
dt-w01 的 relay 使用通知里的 home；旧 token 回退到数据库查找。回复时只启动或复用所属 home 的 daemon，无需 app-server systemd 服务。

```nix
{
  my.codex = {
    enable = true;
    contexts = ["Use the project's development environment."];
    settings.tui.status_line = ["current-dir"];
    homes.wcy = {}; # codex-wcy 使用 ~/.codex-wcy
    homes.ccswitch = {
      excluded-settings = [["model_provider"] ["model_providers"] ["model"] ["model_catalog_json"]];
      removed-paths = [];
    };
  };
}
```

## Secret 文件登记

```nix
{config, lib, cfg, ...}: {
  my.secrets.files.example = lib.mkIf cfg.trusted {
    scope = "trusted";
    file = "example.json";
    format = "json";
    key = "account/token";
    path = "${config.xdg.configHome}/example/token";
  };
}
```

`scope` 选择加密文件所在的 common、trusted 或当前 host 目录；访问范围
由 sops 接收者控制。登记 trusted 文件的 profile 应按 `cfg.trusted` 门控。
没有指定落地路径的条目仍可通过 sops placeholder 使用。

当前 [2FA profile](../profiles/2fa.nix) 使用 `my.secrets.files`，将加密 JSON
树的文件内容按原相对路径分发到 `~/.config/2fa/`，并只在 trusted 主机启用。
env 的分组文件由模块自动处理，不需要逐变量登记。

## 更新规则

新增、删除、重命名私有选项组，或改变其职责、使用方式时，同步更新本文。
内部实现变化无需更新；精确字段说明维护在模块中的选项声明处。
