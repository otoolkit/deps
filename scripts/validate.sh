#!/usr/bin/env bash
# 清单校验 + Bash/Python 语法检查。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if ! command -v python3 >/dev/null 2>&1; then
  printf '[ERROR] 缺少工具: python3\n' >&2
  exit 3
fi
python3 "$ROOT/scripts/validate_manifest.py"
for __f in "$ROOT"/scripts/*.sh "$ROOT"/scripts/build/*.sh "$ROOT"/tests/*.sh; do
  [ -f "$__f" ] || continue
  bash -n "$__f"
done
python3 - "$ROOT" <<'PY'
import ast, glob, os, sys
root = sys.argv[1]
for p in glob.glob(os.path.join(root, "scripts", "*.py")):
    with open(p, "r", encoding="utf-8") as f:
        ast.parse(f.read(), filename=p)
PY
printf 'validate ok\n'
