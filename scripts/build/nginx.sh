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
    --with-http_gzip_static_module --with-http_auth_request_module
  make -s -j"$JOBS"
)

BIN="$SRC/objs/nginx"
[ -f "$BIN" ] || die "构建产物缺失: $BIN"
"$BIN" -v >/dev/null 2>&1 || die "nginx 构建产物无法运行"
mkdir -p "$DEPS_STAGE/bin" "$DEPS_STAGE/libexec" "$DEPS_STAGE/lib/nginx" "$DEPS_STAGE/licenses"
cp "$BIN" "$DEPS_STAGE/libexec/nginx"
chmod 755 "$DEPS_STAGE/libexec/nginx"
# 打包非 glibc 运行库（OpenSSL/pcre2/zlib 等），避免目标机 OpenSSL 版本差异
ldd "$BIN" 2>/dev/null | awk '{ for (i = 1; i <= NF; i++) if ($i ~ /^\//) print $i }' | sort -u | while IFS= read -r __lib; do
  [ -f "$__lib" ] || continue
  __base=${__lib##*/}
  case "$__base" in
    libc.so* | libm.so* | libpthread.so* | libdl.so* | librt.so* | libresolv.so* | ld-linux* | linux-vdso*) continue ;;
  esac
  cp -L "$__lib" "$DEPS_STAGE/lib/nginx/$__base"
done
cat > "$DEPS_STAGE/bin/nginx" <<'SH'
#!/bin/sh
D="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
if [ -d "$D/lib/nginx" ]; then
  LD_LIBRARY_PATH="$D/lib/nginx${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  export LD_LIBRARY_PATH
fi
exec "$D/libexec/nginx" "$@"
SH
chmod 755 "$DEPS_STAGE/bin/nginx"
if [ -f "$SRC/LICENSE" ]; then
  cp "$SRC/LICENSE" "$DEPS_STAGE/licenses/nginx-LICENSE"
else
  log_warn "源码包内未找到 LICENSE"
fi
log_info "nginx installed: $DEPS_STAGE/bin/nginx ($VER, $DEPS_ARCH)"
