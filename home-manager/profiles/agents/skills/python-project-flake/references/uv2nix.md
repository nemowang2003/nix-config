# uv2nix 配方与取舍

以下是可按项目组合的结构，项目名、解释器、extras 和系统列表均需
从目标仓库确定，不是可原样复制的完整 flake。

## 输入与 Python set

用 `follows` 让各构建工具共享依赖输入：

```nix
inputs = {
  nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  pyproject-nix = {
    url = "github:pyproject-nix/pyproject.nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  uv2nix = {
    url = "github:pyproject-nix/uv2nix";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.pyproject-nix.follows = "pyproject-nix";
  };
  pyproject-build-systems = {
    url = "github:pyproject-nix/build-system-pkgs";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.pyproject-nix.follows = "pyproject-nix";
    inputs.uv2nix.follows = "uv2nix";
  };
};
```

在 outputs 的共享作用域加载 workspace：

```nix
workspace = uv2nix.lib.workspace.loadWorkspace { workspaceRoot = self; };
overlay = workspace.mkPyprojectOverlay { sourcePreference = "wheel"; };
mk-python-set = { pkgs, python }:
  (pkgs.callPackage pyproject-nix.build.packages { inherit python; }).overrideScope (
    pkgs.lib.composeManyExtensions [
      pyproject-build-systems.overlays.wheel
      overlay
      # 需要时追加项目专用 overlay；从 prev 取被覆盖的包，避免递归。
    ]
  );
```

`[build-system].requires` 不会自动进入 `uv.lock`；build-system-pkgs 提供
常用后端，但其版本可能随调用方的 `follows` 一起更新。需要固定项目后端
时，显式把它放入依赖组，而不是只放宽版本上限或禁用检查。

## 锁定 uv_build

先确认项目支持的 Python 与后端配置，再查询最新兼容的后端版本。以下
版本仅为示例，不应被当成持续有效的最新版本：

```toml
[build-system]
requires = ["uv_build>=0.13.5,<0.14"]
build-backend = "uv_build"

[dependency-groups]
build = ["uv_build>=0.13.5,<0.14"]
```

用 `uv add --group build 'uv_build>=0.13.5,<0.14'` 或修改声明后运行
`uv lock`，让锁文件记录具体版本、wheel URL 与哈希。依赖组只用于锁定和
提供构建工具，不要把后端放进应用的运行时 `project.dependencies`。

在前述 `composeManyExtensions` 的 workspace overlay 后追加：

```nix
(final: prev: {
  example = prev.example.overrideAttrs (old: {
    uvBuildFlags = (old.uvBuildFlags or []) ++ [ "--force-pep517" ];
    nativeBuildInputs = (old.nativeBuildInputs or [])
      ++ final.resolveBuildSystem { uv-build = []; };
  });
})
```

构建后端 overlay 在前、workspace overlay 在后，后者才能用锁定版本覆盖
默认 `uv-build`。`resolveBuildSystem` 提供这一后端，`--force-pep517` 强制
通过标准接口调用它。单有该参数不会锁定或安装后端。uv 内置后端的快捷
路径在某些无隔离构建中只会对版本范围不匹配发出警告；不能把构建成功
当作使用了锁定后端的证据。检查求值后的后端版本及构建日志，确认调用
外部 `uv_build`。这些 Nix 设置不会自动改变普通 `uv run` 的构建路径；
需要验证 uv 前端也使用外部后端时，另行运行带 `--force-pep517` 的构建。

其他构建后端按实际需要锁定或补覆盖，保留项目现有选择和兼容性约束。

## 多项目版本对齐

同仓库项目可用 `[tool.uv.workspace].members` 组成 workspace；根依赖组
锁定共用后端，各成员保留自己的构建声明和运行依赖。共享 Python set，
用 `{ example = []; }` 分别创建应用环境，避免把所有成员和依赖组打进
每个安装包。运行开发命令时用 `uv run --locked --package example …`。

独立仓库仍保留各自锁文件。用户要求对齐时比较共同依赖，按所有项目的
兼容约束与目标 Python/平台选择较新版本，用 `uv lock --upgrade-package`
定向更新，并验证各项目。不同 Python 版本可能合理地锁定多个版本；
比较目标环境实际选中的版本，不只比较锁文件中最后一条同名记录。Git
依赖还要同步源码 revision 与 Nix input，尤其不能假设旧 tag 已包含新的
后端约束和兼容性修复。

锁文件保证解析版本可控，不保证不同 Nix Python set 产生相同 derivation。
后端通常仅在构建时使用，不进入运行时闭包；独立运行依赖则可能产生
重复存储。只有在用户关注体积或声明体积改善时，才实际检查闭包大小和
引用，不因追求复用绕过锁文件。

## 交付环境

假设项目发行名为 `example`，CLI extra 名为 `cli`：

```nix
python-set = mk-python-set { inherit pkgs python; };
environment = python-set.mkVirtualEnv "example-env" { example = ["cli"]; };
application = (pkgs.callPackages pyproject-nix.build.util {}).mkApplication {
  venv = environment;
  package = python-set.example;
};
```

无 extra 时用 `[]`。`workspace.deps.default` 会读取项目显式配置的
`tool.uv.default-groups`，其中可能有 `dev` 和 `build`，不是纯运行依赖的
保证；生产环境优先显式选项目。`workspace.deps.all` 适合开发环境。对多成员 workspace 仔细检查
成员、extras 和 dependency groups 的选择，避免将其全部作为生产依赖。
需要测试组时检查锁定 uv2nix 的 `workspace.deps.groups` 接口，并将
所需组与项目选择合并。

`mkApplication` 只暴露应用文件，完整 Python 环境可以通过独立输出或
passthru 提供给导入检查和调用方。测试 CLI 时从非源码目录运行，确认
使用的是包内源码。若使用 `${self}/tests` 运行测试，区分源代码测试和
已安装包测试；不要给后者设置指向源码的 `PYTHONPATH`。

## 两种开发工作流

简单 devShell 放入 `pkgs.uv` 和选定 Python，以 `uv sync` / `uv run`
使用项目环境。PyPI 原生 wheel 可能需要额外系统库；逐项验证，避免
无条件设置全局 `LD_LIBRARY_PATH`。

无需 `.envrc`：工具已可用时直接 `uv sync --locked`；否则先手动
`nix develop`。顶层 `[dependency-groups]` 中声明 `dev`、`build`；
若希望普通 `uv sync` 和 `uv run` 同时保留二者，设置
`[tool.uv] default-groups = ["dev", "build"]`，并重新检查生产 Nix
环境的选择。单次 `uv sync --all-groups` 不代表后续普通 `uv run` 也会
保留非默认组。`--all-extras` 与依赖组无关，按项目实际可选功能选择。

`[tool.uv.dependency-groups] dev = { requires-python = ">=3.11" }`
是组的 Python 兼容配置，不是依赖列表的位置；但它会生成新的
`group-requires-python` 锁字段，并非所有 uv2nix 版本都支持。先验证锁定
的解析器，不要为开发工具抬高应用运行版本下限或手改生成的锁文件。
另一种做法是保留兼容的版本范围，由 uv 为旧 Python 锁定旧工具版本，
在 `.python-version` 选定的新 Python 上使用较新版本。

本地构建也要求精确使用锁定后端时，先同步包含 `build` 的环境，再运行：

```bash
uv build --python .venv/bin/python --no-build-isolation --force-pep517
```

显式指定 `.venv` 的 Python，避免 devShell 的 `UV_PYTHON` 将无隔离构建
指向不含后端的基础解释器。隔离构建、uv 内置后端、本地环境中的后端和
Nix 提供的后端是不同的选择路径，不应仅凭 `uv.lock` 或安装版本推断
实际调用了哪一份。分别验证需要支持的开发和部署命令。

Nix 管理 editable 环境时，在生产 Python set 之上单独覆盖：

```nix
editable-python-set = python-set.overrideScope (
  workspace.mkEditablePyprojectOverlay { root = "$REPO_ROOT"; }
);
dev-environment = editable-python-set.mkVirtualEnv "example-dev" workspace.deps.all;
```

将开发环境与 uv 放入 `mkShell.packages`，设置 `UV_NO_SYNC=1`、
`UV_PYTHON=editable-python-set.python.interpreter`、
`UV_PYTHON_DOWNLOADS=never`。shellHook 清除继承的 `PYTHONPATH`，
并将 `REPO_ROOT` 设为本地仓库根目录；如需在无 Git 的源码目录工作，
提供与项目实际布局匹配的回退。不要将 editable overlay 用于发布包。

这种环境中直接使用 Nix 提供的 Python/入口命令；若当前用户要求通过
`uv run` 执行，优先选择简单 devShell。保留已有 editable 工作流时，
确认 uv 使用的是 Nix 提供的环境，验证 `sys.executable`，避免误用
仓库里的旧 `.venv`。

## 运行时适配

- 外部命令通过 wrapper 指向 Nix store 中的可执行文件。应用已有可配置
  命令变量时，可用 `makeWrapper` 的 `--set-default` 提供可覆盖默认值；
  需要按名称发现多个命令时，为应用 wrapper 设置必要的 `PATH`。
- 通过 `ctypes` 等动态加载的库可能无法被 `autoPatchelf` 发现。检查
  实际加载代码，必要时将查找结果补丁为 Nix store 的库路径，并用
  `pkgs.stdenv.hostPlatform.extensions.sharedLibrary` 选择共享库扩展名。
- 后端与代理等独立入口若需要不同 extras，分别构建生产环境，避免
  所有用户都安装完整依赖集合。为每个入口提供明确的 app 和相应检查。

## 上游资料

优先读取目标 flake 锁定的源码；需要联网查接口时使用官方来源：

- [uv2nix getting started](https://pyproject-nix.github.io/uv2nix/usage/getting-started.html)
- [uv2nix 源码与模板](https://github.com/pyproject-nix/uv2nix)
- [pyproject.nix mkApplication](https://pyproject-nix.github.io/pyproject.nix/build/util.html)
- [build-system-pkgs](https://github.com/pyproject-nix/build-system-pkgs)
