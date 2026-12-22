#!/usr/bin/env bash
# 将装配好的 bundle 目录打成 tar.gz 并生成 SHA256SUMS。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
. "$ROOT/scripts/lib.sh"

usage() {
  printf '用法: %s <bundle-dir> [-o OUTDIR]\n' "$(basename "$0")" >&2
}

BUNDLE_IN=""
OUTDIR="$ROOT/dist"
while [ "$#" -gt 0 ]; do
  case "$1" in
    -o | --output) [ "$#" -ge 2 ] || { usage; exit 2; }; OUTDIR=$2; shift 2 ;;
    -h | --help) usage; exit 0 ;;
    -*) log_error "未知参数: $1"; usage; exit 2 ;;
    *) [ -z "$BUNDLE_IN" ] || { usage; exit 2; }; BUNDLE_IN=$1; shift ;;
  esac
done
[ -n "$BUNDLE_IN" ] || { usage; exit 2; }
[ -d "$BUNDLE_IN" ] || die "不是目录: $BUNDLE_IN"
[ -f "$BUNDLE_IN/MANIFEST.json" ] || die "bundle 缺少 MANIFEST.json: $BUNDLE_IN"

need_cmd tar
need_cmd awk
BUNDLE="$(cd "$BUNDLE_IN" && pwd)"
NAME="$(basename "$BUNDLE")"
mkdir -p "$OUTDIR"
OUTDIR="$(cd "$OUTDIR" && pwd)"

# 生成 SHA256SUMS（不包含 SHA256SUMS 自身；临时文件放 bundle 外避免被扫进去）
__sums_tmp="$(mktemp "${TMPDIR:-/tmp}/deps-sha256.XXXXXX")"
(
  cd "$BUNDLE"
  find . -type f ! -name SHA256SUMS | LC_ALL=C sort | while IFS= read -r __f; do
    __rel="${__f#./}"
    printf '%s  %s\n' "$(sha256_file "$__rel")" "$__rel"
  done
) > "$__sums_tmp"
mv "$__sums_tmp" "$BUNDLE/SHA256SUMS"

TAR="$OUTDIR/$NAME.tar.gz"
tar -czf "$TAR" -C "$(dirname "$BUNDLE")" "$NAME"
__sum="$(sha256_file "$TAR")"
printf '%s  %s\n' "$__sum" "$NAME.tar.gz" > "$OUTDIR/$NAME.tar.gz.sha256"
log_ok() { printf '[ OK ] %s\n' "$*" >&2; }
log_ok "packaged: $TAR"
printf '%s\n' "$TAR"
