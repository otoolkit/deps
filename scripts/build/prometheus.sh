#!/usr/bin/env bash
# prometheus 组件构建配方：下载官方双架构 tar.gz，校验 sha256 并提取 promtool。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
. "$ROOT/scripts/lib.sh"

[ -n "${DEPS_ARCH:-}" ] || die "缺少 DEPS_ARCH"
[ -n "${DEPS_STAGE:-}" ] || die "缺少 DEPS_STAGE"
need_cmd curl
need_cmd tar
need_cmd python3

VER="$(python3 "$ROOT/scripts/lock_get.py" prometheus "$DEPS_ARCH" version)"
URL="$(python3 "$ROOT/scripts/lock_get.py" prometheus "$DEPS_ARCH" url)"
SHA="$(python3 "$ROOT/scripts/lock_get.py" prometheus "$DEPS_ARCH" sha256)"
FILE="$(python3 "$ROOT/scripts/lock_get.py" prometheus "$DEPS_ARCH" file)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/deps-prometheus.XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT HUP INT TERM

log_info "download promtool $VER ($DEPS_ARCH): $URL"
curl -fsSL --retry 3 --connect-timeout 15 -o "$TMP/$FILE" "$URL" || die "下载失败: $URL"
ACTUAL="$(sha256_file "$TMP/$FILE")"
[ "$ACTUAL" = "$SHA" ] || die "sha256 不匹配: 期望 $SHA 实际 $ACTUAL"
tar -xzf "$TMP/$FILE" -C "$TMP"
SRC_BIN="$(find "$TMP" -type f -name promtool | awk 'NR==1')"
[ -n "$SRC_BIN" ] && [ -f "$SRC_BIN" ] || die "发布包缺少 promtool"
SRC_DIR="$(dirname "$SRC_BIN")"
mkdir -p "$DEPS_STAGE/bin" "$DEPS_STAGE/licenses"
cp "$SRC_BIN" "$DEPS_STAGE/bin/promtool"
chmod 755 "$DEPS_STAGE/bin/promtool"
if [ -f "$SRC_DIR/LICENSE" ]; then
  cp "$SRC_DIR/LICENSE" "$DEPS_STAGE/licenses/prometheus-LICENSE"
else
  cp "$ROOT/LICENSE" "$DEPS_STAGE/licenses/prometheus-LICENSE"
fi
if [ -f "$SRC_DIR/NOTICE" ]; then cp "$SRC_DIR/NOTICE" "$DEPS_STAGE/licenses/prometheus-NOTICE"; fi
log_info "promtool installed: $DEPS_STAGE/bin/promtool ($VER, $DEPS_ARCH)"
