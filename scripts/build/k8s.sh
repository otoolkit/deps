#!/usr/bin/env bash
# k8s 组件构建配方：下载官方 kubectl 静态二进制并校验 sha256。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
. "$ROOT/scripts/lib.sh"

[ -n "${DEPS_ARCH:-}" ] || die "缺少 DEPS_ARCH"
[ -n "${DEPS_STAGE:-}" ] || die "缺少 DEPS_STAGE"
need_cmd curl
need_cmd python3

VER="$(python3 "$ROOT/scripts/lock_get.py" k8s "$DEPS_ARCH" version)"
URL="$(python3 "$ROOT/scripts/lock_get.py" k8s "$DEPS_ARCH" url)"
SHA="$(python3 "$ROOT/scripts/lock_get.py" k8s "$DEPS_ARCH" sha256)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/deps-k8s.XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT HUP INT TERM

log_info "download kubectl $VER ($DEPS_ARCH): $URL"
curl -fsSL --retry 3 --connect-timeout 15 -o "$TMP/kubectl" "$URL" || die "下载失败: $URL"
ACTUAL="$(sha256_file "$TMP/kubectl")"
[ "$ACTUAL" = "$SHA" ] || die "sha256 不匹配: 期望 $SHA 实际 $ACTUAL"
mkdir -p "$DEPS_STAGE/bin" "$DEPS_STAGE/licenses"
cp "$TMP/kubectl" "$DEPS_STAGE/bin/kubectl"
chmod 755 "$DEPS_STAGE/bin/kubectl"
cp "$ROOT/LICENSE" "$DEPS_STAGE/licenses/k8s-LICENSE"
log_info "kubectl installed: $DEPS_STAGE/bin/kubectl ($VER, $DEPS_ARCH)"
