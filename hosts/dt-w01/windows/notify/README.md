# Windows Desktop → NixOS WSL 通知

Windows 侧的 **ChatGPT Desktop** 与 **Antigravity Desktop** 共用一份极简 PowerShell
`Stop` hook（`notify-wsl.ps1`），通过无窗口 `wsl.exe` 调用 NixOS WSL 上的
`agent-notify`，固定推送给 `xyz`：

- **Server 酱**：读取 `/home/nemo/.config/contacts/serverchan/xyz`（由 `sops-nix` 从
  `secrets/common/contacts/serverchan.json` 自动解密落地）。
- **企业微信**：自动读取 `~/.config/contacts/wecom/xyz`（由 `sops-nix` 从
  `secrets/hosts/dt-w01/contacts/wecom.json` 解密落地）并借 WSL 侧对应机器人的长连接
  调用 `agent-wecom-relay send` 主动推给 `xyz`（ChatGPT Desktop 走 `codex-openai`，Antigravity
  Desktop 走 `antigravity`；这些机器人 `allow_from` 仅限 `nemo`，因此 `xyz` 回复不会触发本地
  agent；需在企微后台确保对应机器人可见范围包含 `xyz`）。

## 部署命令（从 WSL 执行）

```sh
mkdir -p /mnt/c/Users/nemo/.config/agent-notify
cp hosts/dt-w01/windows/notify/notify-wsl.ps1 /mnt/c/Users/nemo/.config/agent-notify/notify-wsl.ps1
cp hosts/dt-w01/windows/notify/codex-hooks.json /mnt/c/Users/nemo/.codex/hooks.json
cp hosts/dt-w01/windows/notify/antigravity-hooks.json /mnt/c/Users/nemo/.gemini/config/hooks.json
```

- **ChatGPT Desktop**：首次添加后需在桌面端 hook 设置里信任该条目，并重开会话生效。
- **Antigravity Desktop**：自动加载 `C:\Users\nemo\.gemini\config\hooks.json`，hook
  会把 Windows `transcriptPath` 交给 WSL `agent-notify` 自动转换为 `/mnt/c/...`
  并输出 `{"decision":"allow"}`。
