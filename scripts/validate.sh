#!/usr/bin/env bash
# 清单校验 + Bash 语法检查。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if ! command -v python3 >/dev/null 2>&1; then
  printf '[ERROR] 缺少工具: python3
' >&2
  exit 3
fi
python3 "$ROOT/scripts/validate_manifest.py"
for __f in "$ROOT"/scripts/*.sh "$ROOT"/tests/*.sh; do
  [ -f "$__f" ] || continue
  bash -n "$__f"
done
printf 'validate ok\n'
