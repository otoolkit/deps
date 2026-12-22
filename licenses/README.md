# 许可证策略与清单

本目录用于存放依赖包的许可证说明与随二进制再分发的许可证全文。
骨架阶段尚未构建二进制，正式构建时会：

1. 在 `licenses/` 下生成 `LICENSES.summary.md` 与每个组件的许可证全文；
2. 在 bundle 的 `MANIFEST.json` 中记录每个组件的 license 与来源；
3. 在发布说明中列出许可变更。

## 组件许可矩阵

| 组件 / 上游 | 许可证 | 备注 |
|---|---|---|
| jq | MIT | 需随包附带版权声明 |
| curl | curl | 宽松许可，需附带版权声明 |
| OpenSSL | Apache-2.0 | 版本 3.x |
| zstd | BSD-3-Clause | |
| xz | 0BSD | |
| unzip | Info-ZIP | 需确认再分发条款 |
| MySQL 客户端 | GPL-2.0 with FOSS Exception | 再分发前法务复核 |
| Valkey（redis 兼容客户端） | BSD-3-Clause | 默认客户端，避免 Redis 新产品许可风险 |
| PostgreSQL 客户端 | PostgreSQL License | 宽松 |
| kubectl / etcdctl / promtool / helm | Apache-2.0 | helm 为可选组件 |
| nginx | BSD-2-Clause | 可选组件 |
| ClickHouse | Apache-2.0 | 规划中 |
| MongoDB 工具 | 待确认 | 规划中，接入前先确认再分发许可 |

## 注意

- 不允许把许可证不明或禁止再分发的二进制打进 Release。
- Redis 7.4+ / 8.x 的许可策略与历史版本不同；本仓库默认使用 Valkey 客户端并通过 wrapper 提供 `redis-cli` 名称。
- 每个正式版本必须附带完整许可证文本与来源 URL（记录在 `manifest/versions.lock.json`）。
