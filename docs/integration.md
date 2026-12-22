# 与工具箱 / ShellKit 的接入约定

## 约定的查找顺序

各 toolbox 解析外部客户端时，按以下优先级查找：

1. `$OTOOLKIT_DEPS_DIR/bin`（显式指定离线依赖目录）
2. `<toolbox-home>/deps/bin`（例如 `~/.local/share/mysql/deps/bin`）
3. 配置项 `<PREFIX>_DEPS_DIR` 下的 `bin/`
4. 系统 `PATH`（兜底）

查到后，建议通过 wrapper 或 RPATH 只在该客户端进程内加载随包动态库，不要全局修改调用方的 `LD_LIBRARY_PATH`。

## 离线安装

```bash
# 由各 toolbox 的 install.sh 提供可选参数（后续版本接入）
./install.sh --with-deps /media/otoolkit-deps-v1.0.0-linux-amd64.tar.gz

# 或手动解压后通过环境变量指定
export OTOOLKIT_DEPS_DIR="$HOME/.local/share/otoolkit-deps/linux-amd64"
```

解压目录默认约定：`~/.local/share/otoolkit-deps/<os>-<arch>/`。

## doctor 输出

接入后 `doctor` 应明确显示每个客户端来自：

- `bundled`：依赖包内的路径与版本
- `system`：系统 PATH 中的路径与版本
- `missing`：均未找到

## MANIFEST.json 约定

bundle 根目录的 `MANIFEST.json`：

```json
{
  "schema": 1,
  "name": "otoolkit-deps",
  "version": "1.0.0",
  "os": "linux",
  "arch": "amd64",
  "libc": "glibc>=2.28",
  "components": [
    {
      "id": "base",
      "version": "1.0.0",
      "binaries": ["bin/jq", "bin/curl"]
    }
  ]
}
```

- `binaries` 是相对 bundle 根目录的路径，必须存在且可执行。
- 架构只能是 `amd64` 或 `arm64`。
- 动态链接的 ELF 二进制必须在 `bin/` 的 wrapper 或 `lib/` 中能找到全部依赖。

## 与 ShellKit 的关系

建议在 ShellKit 上游增加通用 helper（后续阶段）：

- `deps_find_bin NAME`：按上述顺序查找可执行文件并输出绝对路径
- `deps_report NAME`：输出 `bundled|system|missing` 与版本，供 doctor 使用

在 helper 落地前，各 toolbox 可以先用相同的环境变量与目录约定自行实现。

## 可选组件：etcd（k8stoolbox 委托 etcd 工具箱）

`toolboxes.k8s` 默认映射为 `base + k8s`；`etcdctl` 归属 etcd 工具箱（`toolboxes.etcd` = `base + etcd`）。
k8stoolbox 通过 `use_toolbox etcd` 按需调用 etcd 工具箱的 `etcd_*` API，未安装 etcd 工具箱时跳过 etcd 部分并提示，
其余 Kubernetes 功能不受影响。如果需要在同一离线包中为 k8stoolbox 所在机器准备 etcdctl，可显式指定：

    build.sh --arch amd64 --components base,k8s,etcd

etcd 工具箱自身的依赖包：

    build.sh --arch amd64 --components base,etcd

## 可选组件：helm

`helm` 属于可选组件，不在 `toolboxes.k8s` 的默认映射里；需要时显式指定：

    build.sh --arch amd64 --components base,k8s,helm

接入 k8stoolbox 时：

- `doctor` 将 helm 作为可选工具，不因缺失而失败；
- 只读/离线校验命令需要 `KUBECONFIG`，离线 chart 需另行提供本地 `.tgz` 或本地 chart 仓库；
- 客户端查找仍遵循 `$OTOOLKIT_DEPS_DIR/bin` → toolbox deps → 配置 → 系统 `PATH`。
