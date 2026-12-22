#!/usr/bin/env bash
# nginx 组件构建配方：下载 nginx 官方源码包，校验 sha256，在 Linux 上编译配置校验可用二进制。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
. "$ROOT/scripts/lib.sh"

[ -n "${DEPS_ARCH:-}" ] || die "缺少 DEPS_ARCH"
[ -n "${DEPS_STAGE:-}" ] || die "缺少 DEPS_STAGE"
need_cmd curl
need_cmd tar
need_cmd make
need_cmd python3
need_cmd cc

VER="$(python3 "$ROOT/scripts/lock_get.py" nginx "$DEPS_ARCH" version)"
URL="$(python3 "$ROOT/scripts/lock_get.py" nginx "$DEPS_ARCH" url)"
SHA="$(python3 "$ROOT/scripts/lock_get.py" nginx "$DEPS_ARCH" sha256)"
FILE="$(python3 "$ROOT/scripts/lock_get.py" nginx "$DEPS_ARCH" file)"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/deps-nginx.XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT HUP INT TERM

log_info "download nginx $VER ($DEPS_ARCH): $URL"
curl -fsSL --retry 3 --connect-timeout 15 -o "$TMP/$FILE" "$URL" || die "下载失败: $URL"
ACTUAL="$(sha256_file "$TMP/$FILE")"
[ "$ACTUAL" = "$SHA" ] || die "sha256 不匹配: 期望 $SHA 实际 $ACTUAL"
log_info "sha256 ok: $SHA"

tar -xzf "$TMP/$FILE" -C "$TMP"
SRC="$(find "$TMP" -mindepth 1 -maxdepth 1 -type d -name 'nginx-*' | awk 'NR==1')"
[ -n "$SRC" ] || die "源码包结构异常: 未找到 nginx-* 目录"

JOBS="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)"
log_info "configure + build nginx (pcre2/zlib/openssl dev headers required, jobs=$JOBS)"
(
  cd "$SRC"
  ./configure --prefix=/usr/local/nginx \
    --with-http_ssl_module --with-http_v2_module \
    --with-http_realip_module --with-http_stub_status_module \
    --with-http_gzip_static_module --with-http_auth_request_module \
    --quiet
  make -s -j"$JOBS"
)

BIN="$SRC/objs/nginx"
[ -f "$BIN" ] || die "构建产物缺失: $BIN"
mkdir -p "$DEPS_STAGE/bin" "$DEPS_STAGE/licenses"
cp "$BIN" "$DEPS_STAGE/bin/nginx"
chmod 755 "$DEPS_STAGE/bin/nginx"
if [ -f "$SRC/LICENSE" ]; then
  cp "$SRC/LICENSE" "$DEPS_STAGE/licenses/nginx-LICENSE"
else
  log_warn "源码包内未找到 LICENSE"
fi
log_info "nginx installed: $DEPS_STAGE/bin/nginx ($VER, $DEPS_ARCH)"
