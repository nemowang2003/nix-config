# dt-w01 Home Manager 私有模块

## `my.caddy`

[caddy.nix](caddy.nix) 管理 WSL 的 Caddy 用户服务。Windows Tailscale Serve 将
HTTPS 根入口转发至其固定 loopback 端口。各 Web 应用在自己的 profile 中注册固定
后端端口，网关统一将 `/名称` 重定向至 `/名称/`，转发时去掉此前缀，并支持 WebSocket。
前端生成的资源 URL 也需要支持该挂载路径。

当前消费者为 `llama-on-demand.nix`、`diffusion-on-demand.nix`、`dsh.nix`、`maa.nix` 和 `subsonic-middleware.nix`。
`profiles/caddy.nix` 启用网关；具体字段、默认值和约束见 option 声明。

```nix
my.caddy.routes.example = {
  port = 18084; # 应用自身也必须使用这一固定端口
  scope-cookies = true; # HTTP 后端的 Path=/ Cookie 需限制到挂载点时启用
};
```

后端可以位于 WSL，也可以位于 Windows（当前 mirrored 网络下 loopback 互通）。
登记供 tailnet 客户端访问的 Web 应用和 HTTP 服务。桌面进程的私有 IPC 与调试器沿用各自的入口。
