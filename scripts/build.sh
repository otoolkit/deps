#!/usr/bin/env bash
# 构建入口：按组件调度 scripts/build/<component>.sh，生成 MANIFEST 并打成 bundle。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
. "$ROOT/scripts/lib.sh"

usage() {
  cat <<'EOF'
用法: build.sh --arch amd64|arm64 [--components all|base,mysql,...|helm] [--output DIR]
      build.sh --list
      build.sh --help

说明:
  - 组件构建脚本位于 scripts/build/<component>.sh，接收环境变量:
      DEPS_ARCH    amd64 | arm64
      DEPS_STAGE   装配目录（每个组件写入 bin/ lib/ licenses/ 等）
  - 构建完成后生成 MANIFEST.json，并调用 scripts/package.sh 打成 tar.gz。
  - 尚未提供构建配方的组件会以退出码 3 明确报错。
EOF
}

ARCH=""
COMPONENTS=""
OUTPUT="$ROOT/dist"
LIST=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --arch) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; ARCH=$2; shift 2 ;;
    --components) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; COMPONENTS=$2; shift 2 ;;
    --all) COMPONENTS=all; shift ;;
    --output) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; OUTPUT=$2; shift 2 ;;
    --list) LIST=1; shift ;;
    -h | --help) usage; exit 0 ;;
    *) log_error "未知参数: $1"; usage >&2; exit 2 ;;
  esac
done

if [ "$LIST" = "1" ]; then
  python3 - "$ROOT/manifest/components.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
for c in d["components"]:
    print("%s\t%s\t%s" % (c["id"], c.get("status", "?"), ",".join(c.get("binaries", []))))
PY
  exit 0
fi

[ -n "$ARCH" ] || { usage >&2; exit 2; }
case "$ARCH" in amd64 | arm64) ;; *) log_error "不支持的架构: ${ARCH}（可选 amd64|arm64）"; exit 2 ;; esac
[ -n "$COMPONENTS" ] || { usage >&2; exit 2; }
need_cmd python3
need_cmd tar

if [ "$COMPONENTS" = "all" ]; then
  COMPONENTS=$(python3 - "$ROOT/manifest/components.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
print(",".join(c["id"] for c in d["components"] if c.get("status") == "active"))
PY
)
fi

mkdir -p "$OUTPUT"
OUTPUT="$(cd "$OUTPUT" && pwd)"
STAGE="$OUTPUT/stage-linux-$ARCH"
rm -rf "$STAGE"
mkdir -p "$STAGE/bin" "$STAGE/lib" "$STAGE/licenses"
export DEPS_ARCH="$ARCH"
export DEPS_STAGE="$STAGE"
REPO_VER="$(tr -d '[:space:]' < "$ROOT/VERSION")"

old_ifs=$IFS
IFS=,
for comp in $COMPONENTS; do
  IFS=$old_ifs
  [ -n "$comp" ] || continue
  script="$ROOT/scripts/build/$comp.sh"
  if [ ! -f "$script" ]; then
    log_error "组件构建脚本尚未实现: $script"
    log_info "请先补齐 scripts/build/$comp.sh 与 versions.lock.json 版本锁定"
    exit 3
  fi
  log_info "build component: $comp (arch=$ARCH)"
  bash "$script" || { log_error "组件构建失败: $comp"; exit 1; }
done
IFS=$old_ifs

python3 "$ROOT/scripts/make_manifest.py" --stage "$STAGE" --arch "$ARCH" --components "$COMPONENTS"

case "$COMPONENTS" in
  *,*) BUNDLE_NAME="otoolkit-deps-v$REPO_VER-linux-$ARCH" ;;
  *) BUNDLE_NAME="deps-$COMPONENTS-v$REPO_VER-linux-$ARCH" ;;
esac
BUNDLE="$OUTPUT/$BUNDLE_NAME"
rm -rf "$BUNDLE"
mv "$STAGE" "$BUNDLE"
TARBALL="$(bash "$ROOT/scripts/package.sh" "$BUNDLE" -o "$OUTPUT" 2>/dev/null)"
log_info "bundle ready: $TARBALL"
printf '%s\n' "$TARBALL"
