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
| `my.codex` | [codex.nix](codex.nix) | 配合上游 `programs.codex` 提供私有扩展：包装官方启动器与可扩展的额外 home、组合 instructions、在 activation 时通过 Home Manager `mkImpureConfigMerger` 合并可写配置并自动信任 Nix store 管理的 hooks；由 [Codex profile](../profiles/agents/codex/default.nix) 和主机覆盖使用。 |
| `my.claude` | [claude.nix](claude.nix) | `home-directories` 列出所有 Claude 配置目录（官方与各 provider home），供 `agent-history` 与 dt-w01 `agent-wecom-relay` 使用；由 [Claude Code profile](../profiles/agents/claude-code.nix) 登记。 |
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
| Codex | 每个 `CODEX_HOME` 的 `skills/<name>` | [codex.nix](codex.nix) 合入 `programs.codex.skills`，复用官方与额外 home 的分发 |
| Claude Code | 官方和各 provider 配置目录的 `skills/<name>` | [claude-code.nix](../profiles/agents/claude-code.nix) 转发到上游并分发到 provider homes |
| Antigravity | `~/.gemini/config/skills/<name>` | [Antigravity profile](../profiles/agents/antigravity/default.nix) 分发公共技能 |

新增 agent 集成时，同时接入公共 context 和 skills。agent 专用技能继续使用
对应的 `programs.<agent>.skills`，以属性集追加，避免整目录
路径与公共属性集无法合并。Claude 的 provider homes 只复制公共技能，官方目录
的私有技能和运行时插件仍由各 home 独立管理。技能描述是发现入口，不把全文塞进
全局 instructions；技能使用当前 agent 的加载和委派工具，不依赖特定模型。

公共目录包含原有的 `pro-brief`、`python-project-flake`，八项从 Matt Pocock 的
skills 适配的工程流程技能（`diagnosing-bugs`、`code-review`、`retro`、
`writing-for-agents`、`handoff`、`domain-modeling`、`tdd`、`implement-spec`），
科研审查技能 `research-gate` 与 `experiment-audit`，以及显式跨代理委派技能
`delegate`（见下文）。Matt Pocock 适配版各自保留固定版本的来源链接和 MIT 许可证，
使用本地验收条件，无需预设 issue tracker，不强加确认门槛，提交与集成遵循当前仓库规则。

Codex 专用的 [`astra-orchestrator`](../profiles/agents/codex/skills/astra-orchestrator/SKILL.md)
通过 `programs.codex.skills` 分发到各 Codex home。其 `agents/openai.yaml` 设置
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
允许访问工作区外的文件，终端沙箱关闭，并开启 `sharedServer = "auto-start"`
以支持断连续接。`agy` 启动器默认注入 `AGY_CLI_MAC_OPTION_AS_ALT=0`，避免
macOS 中文输入法引号被误判为 Option 快捷键。
在 `agy` 内输入 `/resume` 打开历史会话选择器，按 `Ctrl+F` 切换工作区分组。

## 跨代理原生 CLI 委派（`delegate` 技能）

公共技能 [delegate](../profiles/agents/skills/delegate/SKILL.md)（显式调用：
`allow_implicit_invocation = false` / `disable-model-invocation: true`）
在用户手动触发 `/delegate` 或 `$delegate` 时，指导主代理直接调用本地
`codex exec`、`claude -p`、`agy -p` 原生无头命令（原生支持 `--model`、思考强度、
只读沙箱与 `resume` 续接，无需额外 ACP/MCP 中间层）。

## Codex 的可写配置

标准配置直接写在上游 `programs.codex`（`enable`、`enableMcpIntegration`、`settings`、
`skills`、`hooks`、`profiles`、`rules` 等），`my.codex` 不再镜像上游选项，只承载
多 home 与可写配置等私有扩展（`package`、`contexts`、`homes`、`hooks-for-home`、
`removed-paths`、`profile-removed-paths`、`reserved-home-names`、`home-directories`）。
当 `programs.codex.enable = true` 时自动生效；上游 `programs.codex.mutableSettings`
须保持 `false`，由 `my.codex` 负责将 `~/.codex-openai` 与额外 home 的配置合并为可写文件。
未包装的 Codex 二进制通过 `my.codex.package` 指定，模块会将其包装成固定 `CODEX_HOME`
的官方启动器后写入 `programs.codex.package`，同时供各 `codex-<名称>`、hook 自动信任
与 `agent-wecom-relay` 复用。

`my.codex.contexts` 接受文本或文件路径，在 `my.agents.context-text` 之后追加，
组合后交给 `programs.codex.context` 生成 instructions。Codex 特有的补充放这里，
与其它 agent 共用的内容放 `my.agents.context`。

每台主机生成 `~/.codex-openai`、`~/.codex-ccswitch` 和 `~/.codex-wcy`。
官方 `codex` 启动器固定设置 `CODEX_HOME=~/.codex-openai`，保留同一包的补全与辅助程序
（不再导出全局 `CODEX_HOME` 会话环境变量）。
`programs.codex.settings` 等顶层声明默认写入官方 home，并作为额外 home 的公共声明来源。
activation 只维护声明的配置，不检查、猜测或迁移旧 home，也不搬动旧 profile。
已有 home 的迁移由用户先手动运行
`codex-home-migrate`（独立仓库 `nemowang2003/codex-home-migrate`，不作为本仓库 flake input），明确指定源与目标，
直接通过 `nix run github:nemowang2003/codex-home-migrate` 按需运行。

新增 home 只需声明 `my.codex.homes.<名称> = {};`，即生成 `codex-<名称>` 命令，
固定设置 `CODEX_HOME=~/.codex-<名称>` 后调用原始 Codex 二进制，并复用 `codex` 的 zsh 补全。
名称使用小写字母、数字和连字符；`openai` 保留给官方 home。
`reserved-home-names` 还保留 `forall`、`list-sessions`、`notify` 等
PATH 中辅助命令的后缀；新增辅助命令时扩展此列表，避免覆盖启动器。
`agent-notify`（独立仓库 `nemowang2003/agent-notify`）保留在 PATH 中，用于 Stop hook 通知与手动 `drain`。
每个额外 home 继承声明的 instructions、skills、rules、MCP、配置与普通 profiles。
跨代理/跨 home 委派由显式共享技能 `delegate` 直接调用原生无头 CLI 承担；activation 同时清理旧 `mcp_servers.codex-crosshome-subagent`、`mcp_servers.codex-worker` 和已废弃的 agent LSP MCP 条目。
认证、session、运行时模型选择和自行安装的 plugins/skills 各自独立，不复制其他 home 的运行时文件。
WCY 仅声明空 home，使用公共配置与默认 OpenAI provider。
`codex-ccswitch`（`~/.codex-ccswitch`）与 `claude-ccswitch`（`~/.claude-ccswitch`）共同由
`llm-agents` 的 `cc-switch-cli` 管理 provider、模型和认证。安装的 `cc-switch` 启动器同时固定
`CODEX_HOME=~/.codex-ccswitch` 与 `CLAUDE_CONFIG_DIR=~/.claude-ccswitch`，例如
`cc-switch --app codex provider list` 或 `cc-switch --app claude provider list`；切换后分别运行
`codex-ccswitch` 或 `claude-ccswitch`。
`~/.claude-ccswitch/settings.json` 通过 `mkImpureConfigMerger` 保持可写，activation 只合入共享
UI/权限/hooks 设置，保留 `cc-switch` 写入的 provider、模型和认证字段。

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
为各 home 配置 `agent-notify notify codex` Stop hook，activation 中的
`trust-codex-hooks` 会自动将 Nix store 管理的 `hooks.json` 哈希写入各 home 的
`config.toml`（`hooks.state`）以保持受信任状态。

所有 home 都使用显式名称，是为了避免在 `$HOME` 运行其他 home 时，把另一份
`~/.codex` 全局配置识别为 project-local 配置。Codex 0.162.1 只跳过与当前
`CODEX_HOME` 相同的 `.codex`；受信任的项目层仍可覆盖模型设置并发现 hooks。
因此迁移后应让旧 `~/.codex` 不再承载全局配置，也不保留兼容 symlink。
详细原因、版本化源码与迁移工具的适用范围见独立仓库 `nemowang2003/codex-home-migrate` 的
`README.md`。

主 TOML 与 profile TOML 在 activation 时逐字段合并，保留声明中未提及的
运行时数据；删除声明不会自动清除已有字段。`removed-paths`、
`homes.<名称>.removed-paths`、`profile-removed-paths` 分别清理官方配置、额外 home 配置和
普通 profile 的旧路径。旧 profile 的模型偏好和历史如何迁移，也由用户手动决定。

只读 `home-directories` 列出所有 home 的绝对路径，供 `agent-history`
和 dt-w01 的 `agent-wecom-relay` 服务使用。

Stop hook 通过 `agent-notify notify <label> --url-file <path>` 发送 ServerChan 通知
（本机 CLI 显式指向 `$XDG_CONFIG_HOME/contacts/serverchan/nemo`，标题为
`codex`/`claude`/`antigravity@<hostname>`），联系人凭据由
[notifications.nix](../profiles/agents/notifications.nix) 按当前主机可访问的作用域
自动扫描 `secrets/{common,trusted,hosts/<hostname>}/contacts/*.json` 并展开到
`$XDG_CONFIG_HOME/contacts/<channel>/<person>`；其中 ServerChan 放在 `common/` 供所有主机使用，
企业微信通讯录与机器人凭据仅归属 `dt-w01`（`secrets/hosts/dt-w01/`）。
在 `dt-w01` 上同时附带 `--wecom-relay-bot <bot> --wecom-userid-file .../wecom/nemo --switch-hint`，
把各终端 home 的回复推到对应企微机器人并附带目录与 `/switch <session_id>` 提示
（由 `agent-wecom-relay` 自身拉起的会话因带有 `AGENT_RELAY_BOT`/`AGENT_NOTIFY_SKIP_WECOM` 自动跳过企微推送以免重复）。
企业微信交互中继由 dt-w01 的 `agent-wecom-relay` 用户服务承担（见
[wecom-relay.nix](../../hosts/dt-w01/home-manager/profiles/wecom-relay.nix)），
从 `secrets/hosts/dt-w01/cc-connect.json` 映射各 `harness × home` 智能机器人，每个机器人仅绑定
单一联系人（默认 `nemo`，读取 `$XDG_CONFIG_HOME/contacts/wecom/<contact>`）。

多 home 会话浏览、恢复与删除由独立仓库 `nemowang2003/agent-history` 承担，
[history.nix](../profiles/agents/history.nix) 根据 `my.codex.home-directories`
与 `my.claude.home-directories` 生成 `~/.config/agent-history/config.toml`（也支持
`agent-history --auto` 自动扫描 `~/.codex*` 与 `~/.claude*`）。

```nix
{pkgs, ...}: {
  programs.codex = {
    enable = true;
    settings.tui.status_line = ["current-dir"];
  };
  my.codex = {
    package = pkgs.llm-agents.codex;
    contexts = ["Use the project's development environment."];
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

当前 `my.secrets.files` 的主要使用者包括：

- [2FA profile](../profiles/2fa.nix)：将加密 JSON 树按原相对路径分发到 `~/.config/2fa/`（仅 trusted 主机）。
- [notifications.nix](../profiles/agents/notifications.nix)：按当前主机可访问的作用域扫描 `contacts/*.json` 并展开到 `~/.config/contacts/`。
- [ssh.nix](../profiles/ssh.nix)：按 `host > trusted > common` 优先级汇总加密 `ssh-config` 片段，结合 `public-ips` 渲染 `~/.ssh/config.d/hosts`。
- [wecom-relay.nix](../../hosts/dt-w01/home-manager/profiles/wecom-relay.nix)：`dt-w01` 企微机器人凭据。

env 的分组文件由模块自动处理，不需要逐变量登记。

## 更新规则

新增、删除、重命名私有选项组，或改变其职责、使用方式时，同步更新本文。
内部实现变化无需更新；精确字段说明维护在模块中的选项声明处。
