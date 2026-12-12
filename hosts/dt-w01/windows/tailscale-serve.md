# dt-w01 的 Tailscale Serve 入口

Windows Tailscale Serve 为 tailnet 提供 HTTPS。它的根路由指向 Windows
通过 WSL localhost 转发访问的 `http://127.0.0.1:18080`。Caddy 和应用均绑定
WSL loopback，由此主机的 Home Manager 配置管理。

| 公开路径 | WSL 后端 |
| --- | --- |
| `/llm/` | llama-on-demand，`127.0.0.1:18081` |
| `/diffusion/` | diffusion-on-demand，`127.0.0.1:18082` |
| `/dsh/` | DeepSeek Harness Linux Web backend，`127.0.0.1:18083` |
| `/maa/` | MAA，`127.0.0.1:18085` |
| `/subsonic/` | Subsonic middleware，`127.0.0.1:18086` |

Caddy 对缺少末尾斜杠的挂载根路径返回 308，并保留查询字符串。其余请求在转发前去掉挂载
前缀。Diffusion 的 `root_path` 用于生成带前缀的 URL。新增同类应用时，在
[应用 profile](../home-manager/profiles/) 中通过
[`my.caddy.routes`](../home-manager/modules/README.md) 注册固定端口。网关由
[caddy.nix](../home-manager/modules/caddy.nix) 管理，入口端口为 18080。

DSH 使用 flake 锁定的 `llm-agents.dsh`，独立存储 Linux 配置、凭据和会话于
`~/.dsh/`，不修改 Windows 桌面版的数据。公开地址和受信任主机名均配置为
`https://dt-w01.tail8efa14.ts.net/dsh/`；Caddy 将登录 Cookie 限制到 `/dsh/`
并加上 `Secure`。首次登录需使用 DSH 启动时输出的带 token 链接，可在本机执行
`journalctl --user -u dsh -b -o cat` 查看；完成登录后直接访问 `/dsh/`。
启动链接包含凭据，不应分享。模型供应商和 API key 可在 Linux Web 界面单独配置。

## Subsonic

`dt-w01` 的 Subsonic 用户服务设置了 `SUBSONIC_AUTH=disabled`，由 tailnet 策略
控制谁能访问入口。获准访问的客户端均可读写同一份歌单。SQLite 歌单位于
`~/.local/state/subsonic-middleware/library.sqlite3`。

手机接入同一 tailnet 后，在 Tempus 的服务器地址填
`https://dt-w01.tail8efa14.ts.net/subsonic/`。Tempus 表单可填用户名 `music`
和任意非空占位密码，并保留默认的 token 登录。Caddy 会把 `/subsonic` 跳转至
`/subsonic/`，API 使用 `/subsonic/rest/…`。这些请求复用 Windows Serve 的根路由。

播放和下载请求会返回临时 HTTPS 跳转。Tempus 自动跟随，音频由手机直接从 CDN 获取。
搜索、封面、歌单和播放地址查询仍经过 Windows Serve。

应用改动合并并发布到 GitHub 默认分支 `main` 后，在 `nix-config` 运行
`nix flake update subsonic-middleware` 更新锁定版本。验证并提交锁文件后运行
`nix develop -c rebuild` 应用到此主机。

## 恢复 Windows Serve

首次配置或恢复 Windows Serve 时，先激活 Home Manager 并确认 Windows 能访问
`http://127.0.0.1:18080/diffusion/`。在 Windows PowerShell 中执行：

```powershell
tailscale serve --bg --https=443 http://127.0.0.1:18080
tailscale serve status
```

从旧配置迁移时，确认原来的 `/llm/` 和 `/diffusion/` 挂载已经移除，否则更具体的
Serve 路由会优先匹配。应用重启由 systemd 管理，Windows 端根路由持续指向 Caddy。
