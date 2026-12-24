# OToolkit Deps

OToolkit 家族的**离线第三方依赖仓库**：为各工具箱提供统一版本、可校验、可离线携带的第三方 CLI 与运行库，目标支持 **Linux 双架构（amd64 / arm64）**。

> 家族入口：[OToolkit 工具箱矩阵](https://otoolkit.github.io/toolboxes/) · 人工使用：[离线使用指南](https://otoolkit.github.io/usage/) · 可选 AI：[AI 使用指南](https://otoolkit.github.io/ai-guide/) / [llms.txt](https://otoolkit.github.io/llms.txt) · 所属组织：[OToolkit](https://github.com/otoolkit)
>
> 离线、无 AI 也能使用：预构建依赖包完全离线消费，不依赖任何 AI / 模型 / API Key；只有重新构建依赖包时才需要联网下载源码/二进制并校验 sha256。脚本入口见 `scripts/`，AI / 自动化参考见 [docs/llms.txt](docs/llms.txt)。

> 当前版本 **0.1.0（全组件构建配方阶段）**：组件清单、兼容矩阵、打包/校验工具和 CI 已建立；
> 已实现双架构构建与校验的组件：`base`（jq/curl/openssl/tar/gzip/xz/zstd/unzip，源码构建+官方 jq 二进制）、`mysql`（MySQL 8.4.13 官方 Generic Linux 包）、`redis`（Valkey 9.2.2，源码构建）、`pgsql`（PostgreSQL 19.0，源码构建）、`k8s`（kubectl v1.38.0）、`etcd`（etcdctl v3.7.5）、`prometheus`（promtool v3.17.0）、`helm`（v3.22.2，可选）、`nginx`（1.30.9，源码构建，可选）；
> 仅剩规划中的 `clickhouse`、`mongodb`。

## 为什么单独建仓库

- 各 toolbox 仓库只保留接入逻辑，不把二进制提交进各自的 git 历史。
- 统一管理版本、校验和、许可证与安全更新，避免每个工具箱各自下载/编译一套。
- 离线交付时只需携带一个 `deps` 压缩包，即可补齐 `jq`、`mysql` 客户端、`redis-cli`、`psql` 等工具。

## 非目标

不打包依赖宿主机服务或内核能力的工具：`virsh`、`qemu-img`、`docker`、`podman`、`systemctl`、`ss`、`smartctl` 等仍由宿主机提供。
也不包含 `shellkit`（由各工具箱随仓库自带）。

## 仓库结构

    manifest/
      components.json     组件清单：组件内容、二进制、许可证、与工具箱的映射
      versions.lock.json  版本锁定清单（全部 active/可选组件已锁定版本、URL 与 sha256）
      compatibility.json  架构、glibc 基线、目标发行版矩阵
    scripts/
      validate.sh         清单校验统一入口
      validate_manifest.py 清单一致性校验
      build.sh            构建入口（按组件调度 scripts/build/<component>.sh，生成 MANIFEST 并打包）
      make_manifest.py    根据装配目录生成 bundle 的 MANIFEST.json
      lock_get.py         读取 versions.lock.json 中的组件锁定字段
      build/*.sh          各组件构建配方（预编译下载或源码编译 + sha256 校验 + 装配）
      package.sh          将装配好的 bundle 目录打成 tar.gz 并生成 SHA256SUMS
      verify.sh           校验依赖包（校验和、MANIFEST、二进制、许可证目录）
      lib.sh              公共 Bash 函数
    docs/
      integration.md      与各 toolbox / ShellKit 的接入约定
      llms.txt            离线 AI / 自动化参考（组件、脚本、约束）
    licenses/
      README.md           许可证策略与组件许可矩阵
    tests/
      test_tooling.sh     工具链自测
    .github/workflows/
      ci.yml              清单与脚本检查
      release.yml         双架构构建、校验并自动发布 GitHub Release（v* tag）

## 组件清单

| 组件 | 状态 | 二进制 | 覆盖工具箱 |
|---|---|---|---|
| `base` | active | jq、curl、openssl、tar、gzip、xz、zstd、unzip | 全部工具箱 |
| `mysql` | active | mysql、mysqldump、mysqladmin | mysql |
| `redis` | active | valkey-cli（默认）+ redis-cli 兼容入口 | redis |
| `pgsql` | active | psql、pg_dump、pg_restore、pg_basebackup | pgsql |
| `k8s` | active | kubectl | k8s |
| `helm` | optional | helm（仅需要 Helm 发布管理时） | k8s（可选） |
| `etcd` | active | etcdctl | etcd（k8s 需要 etcd 能力时配合 etcd 工具箱） |
| `prometheus` | active | promtool | prometheus |
| `nginx` | optional | nginx（仅配置校验场景） | nginx（可选） |
| `clickhouse` | planned | clickhouse-client | clickhouse |
| `mongodb` | planned | mongosh、mongodump、mongorestore | mongodb |

完整数据见 [manifest/components.json](manifest/components.json)。

### 构建配方进展

- 已实现（官方预编译/二进制包）：`helm`、`k8s`、`etcd`、`prometheus`、`mysql`（MySQL 8.4.13 官方 Generic Linux 包）
- 已实现（源码构建，CI 双架构验证）：`base`、`redis`（Valkey 9.2.2）、`pgsql`（PostgreSQL 19.0）、`nginx`（1.30.9，可选）
- 规划中：`clickhouse`、`mongodb`
- 兼容基线：构建在 `rockylinux:8`（glibc 2.28）容器内执行，确保源码构建产物在 glibc 2.28 目标发行版可运行；`nginx` 通过 wrapper 加载随包 OpenSSL/pcre2/zlib 动态库，避免目标机 OpenSSL 版本差异。

## etcd 组件说明

- **归属**：`etcdctl` 属于独立的 etcd 工具箱（`toolboxes.etcd` = `base + etcd`），k8stoolbox 只保留 Kubernetes 编排层。
- **k8s 默认映射**：`toolboxes.k8s` 为 `base + k8s`，不再默认带 `etcd`；k8stoolbox 在备份/恢复/升级预检/空间分析中按需 `use_toolbox etcd`，未安装 etcd 工具箱时跳过 etcd 部分并提示，其余功能照常可用。
- **按需组合**：确实需要在同一离线包装备 etcdctl（或给 k8stoolbox 同机准备 etcd 工具箱）时，可显式选择 `etcd` 组件，例如 `--components base,k8s,etcd`；etcd 工具箱本身的依赖包使用 `--components base,etcd`。

## Helm 组件说明

- **定位**：Helm 是可选组件，当前 `k8stoolbox` 的代码与命令还没有直接使用 helm，因此不进入 `base` / `k8s` 默认组合；需要时显式选择 `helm` 组件。
- **二进制**：官方 Linux 发布包提供 `amd64` 与 `arm64`；Helm 是 Go 静态二进制，通常不依赖额外共享库，仍按统一流程校验 sha256、架构与许可证。
- **当前状态**：已锁定 `v3.22.2`（Helm 3.x 最新维护线），`scripts/build/helm.sh` 支持双架构下载、校验与装配；已验证构建 `deps-helm-v0.1.0-linux-amd64.tar.gz` 与 `deps-helm-v0.1.0-linux-arm64.tar.gz` 并通过 `verify.sh`。Helm 4.x（如 `v4.3.3`）可后续作为可选变体。
- **kubeconfig**：Helm 需要可用的 `KUBECONFIG` 或 `~/.kube/config`，这部分属于集群接入信息，不随依赖包分发，由现场配置或已有 kubeconfig 提供。
- **离线 chart**：Helm CLI 本身不含 chart；离线环境还需要把 chart 包（`.tgz`）或 chart 仓库（`helm repo index` / OCI 镜像）作为单独的 chart 资产包提供，建议由交付工程或独立的 chart 资产清单管理，不混入 `deps` 二进制包。
- **插件**：默认不打包 plugins（如 helm-diff、helm-secrets 等）；如确有需要，按插件单独锁定版本、校验和与许可证后再纳入。
- **使用前提**：集群访问与 RBAC 权限（helm 的 `list/get/install/upgrade` 等需要对应 kubeconfig 和权限），离线安装 chart 时需指定本地 `--repo`（本地静态仓库或 OCI 镜像）或直接安装 `.tgz` 包。

## 双架构与兼容基线

- 架构：`amd64`（x86_64）与 `arm64`（aarch64），仅限 Linux。
- glibc 主基线：`glibc >= 2.28`（覆盖 Ubuntu 20.04+、Debian 11+、Kylin V10、UOS、openEuler 等）。
- CentOS 7（glibc 2.17）作为 `planned` 兼容轨，按组件采用静态构建或单独打包。
- macOS 不纳入依赖包，只作为开发环境。

详见 [manifest/compatibility.json](manifest/compatibility.json)。

## 产物约定

    otoolkit-deps-v<ver>-linux-amd64.tar.gz
    otoolkit-deps-v<ver>-linux-arm64.tar.gz
    deps-<component>-v<ver>-linux-amd64.tar.gz
    deps-<component>-v<ver>-linux-arm64.tar.gz
    SHA256SUMS

单个 bundle 解压后结构：

    otoolkit-deps-v<ver>-linux-<arch>/
    ├── bin/
    ├── lib/
    ├── share/ca-certificates/cacert.pem
    ├── licenses/
    ├── MANIFEST.json
    └── SHA256SUMS

## 工具用法

依赖仓库自身的工具需要 `bash`、`python3`、`tar` 与 sha256 工具（`sha256sum` 或 `shasum`）。

    # 校验组件/版本/兼容清单一致性
    bash scripts/validate.sh

    # 运行工具链自测
    bash tests/test_tooling.sh

    # 查看构建入口帮助
    bash scripts/build.sh --help

    # 构建 helm 可选组件（amd64 / arm64 分别执行）
    bash scripts/build.sh --arch amd64 --components helm --output dist
    bash scripts/build.sh --arch arm64 --components helm --output dist

    # 验证一个已装配好的 bundle
    bash scripts/verify.sh /path/to/otoolkit-deps-v1.0.0-linux-amd64

    # 发布：推送 v* 标签会构建全组件双架构包、verify 并自动创建 GitHub Release
    git tag v0.1.0 && git push origin v0.1.0

## 给 AI / 自动化用

- 离线参考：[docs/llms.txt](docs/llms.txt)（站点总览：<https://otoolkit.github.io/llms.txt>）
- 机器可读清单：`manifest/components.json`、`manifest/versions.lock.json`、`manifest/compatibility.json`
- 人工 / 无 AI 使用同样完整：直接运行 `scripts/` 下脚本并按 [docs/integration.md](docs/integration.md) 消费预构建包，不需要任何 AI 服务
- 约束：工具脚本需要 Bash、Python 3、tar 与 sha256 工具；构建需联网下载并校验 sha256，消费预构建包完全离线

## 接入约定与许可证

- 工具箱接入方式见 [docs/integration.md](docs/integration.md)。
- 各组件许可证与再分发注意事项见 [licenses/README.md](licenses/README.md)。

## 路线

1. **骨架（已完成）**：清单、兼容矩阵、工具脚本、CI 骨架。
2. **官方预编译/二进制组件（已完成）**：已锁定并实现 `helm`（v3.22.2）、`k8s`（kubectl v1.38.0）、`etcd`（etcdctl v3.7.5）、`prometheus`（promtool v3.17.0）、`mysql`（MySQL 8.4.13 官方 Generic Linux 包）的双架构构建与校验。
3. **源码构建组件（已完成）**：`base`、`redis`（Valkey 9.2.2）、`pgsql`（PostgreSQL 19.0）、`nginx`（1.30.9 可选）双架构构建与校验；离线容器冒烟测试待后续。
4. **接入与发布（部分完成）**：GitHub Release 自动发布已实现（`v*` tag）；各 toolbox 接入 ShellKit 依赖查找待实现。
5. **计划组件**：`clickhouse`、`mongodb`，以及 SBOM 与自动更新检查。
