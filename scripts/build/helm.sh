#!/usr/bin/env bash
# helm 组件构建配方：下载官方双架构发布包，校验 sha256 并装入 stage。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
. "$ROOT/scripts/lib.sh"

[ -n "${DEPS_ARCH:-}" ] || die "缺少 DEPS_ARCH"
[ -n "${DEPS_STAGE:-}" ] || die "缺少 DEPS_STAGE"
need_cmd curl
need_cmd tar
need_cmd python3

VER="$(python3 "$ROOT/scripts/lock_get.py" helm "$DEPS_ARCH" version)"
URL="$(python3 "$ROOT/scripts/lock_get.py" helm "$DEPS_ARCH" url)"
SHA="$(python3 "$ROOT/scripts/lock_get.py" helm "$DEPS_ARCH" sha256)"
FILE="$(python3 "$ROOT/scripts/lock_get.py" helm "$DEPS_ARCH" file)"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/deps-helm.XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT HUP INT TERM

log_info "download helm $VER ($DEPS_ARCH): $URL"
curl -fsSL --retry 3 --connect-timeout 15 -o "$TMP/$FILE" "$URL" || die "下载失败: $URL"
ACTUAL="$(sha256_file "$TMP/$FILE")"
if [ "$ACTUAL" != "$SHA" ]; then
  die "sha256 不匹配: 期望 $SHA 实际 $ACTUAL"
fi
log_info "sha256 ok: $SHA"

tar -xzf "$TMP/$FILE" -C "$TMP"
SRC_BIN="$TMP/linux-$DEPS_ARCH/helm"
[ -f "$SRC_BIN" ] || die "发布包缺少 linux-$DEPS_ARCH/helm"
mkdir -p "$DEPS_STAGE/bin" "$DEPS_STAGE/licenses"
cp "$SRC_BIN" "$DEPS_STAGE/bin/helm"
chmod 755 "$DEPS_STAGE/bin/helm"
SRC_LIC="$TMP/linux-$DEPS_ARCH/LICENSE"
if [ -f "$SRC_LIC" ]; then
  cp "$SRC_LIC" "$DEPS_STAGE/licenses/helm-LICENSE"
else
  log_warn "发布包内未找到 LICENSE: linux-$DEPS_ARCH/LICENSE"
fi
log_info "helm installed: $DEPS_STAGE/bin/helm ($VER, $DEPS_ARCH)"
