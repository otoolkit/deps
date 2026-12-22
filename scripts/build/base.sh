#!/usr/bin/env bash
# base 组件构建配方：下载 jq 官方静态二进制并从源码编译 openssl/curl/tar/gzip/xz/zstd/unzip。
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
need_cmd perl

TMP="$(mktemp -d "${TMPDIR:-/tmp}/deps-base.XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT HUP INT TERM
JOBS="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)"

dl_item() {
  __name="$1"
  __file="$(python3 "$ROOT/scripts/lock_get.py" base "$DEPS_ARCH" file "$__name")"
  __url="$(python3 "$ROOT/scripts/lock_get.py" base "$DEPS_ARCH" url "$__name")"
  __sha="$(python3 "$ROOT/scripts/lock_get.py" base "$DEPS_ARCH" sha256 "$__name")"
  __dest="$TMP/$__name-$__file"
  log_info "download $__name: $__url"
  curl -fsSL --retry 3 --connect-timeout 15 -o "$__dest" "$__url" || die "下载失败: $__url"
  __actual="$(sha256_file "$__dest")"
  [ "$__actual" = "$__sha" ] || die "$__name sha256 不匹配: 期望 $__sha 实际 $__actual"
  printf '%s' "$__dest"
}

extract_src() {
  __archive="$1"
  __pattern="$2"
  __dir="$(mktemp -d "$TMP/extract.XXXXXX")"
  case "$__archive" in
    *.tar.xz) tar -xJf "$__archive" -C "$__dir" ;;
    *.tar.gz | *.tgz) tar -xzf "$__archive" -C "$__dir" ;;
    *.tar.bz2) tar -xjf "$__archive" -C "$__dir" ;;
    *) die "不支持的归档格式: $__archive" ;;
  esac
  __found="$(find "$__dir" -mindepth 1 -maxdepth 1 -type d -name "$__pattern" | awk 'NR==1')"
  [ -n "$__found" ] || die "源码包结构异常: $__archive 未找到 $__pattern"
  printf '%s' "$__found"
}

mkdir -p "$DEPS_STAGE/bin" "$DEPS_STAGE/libexec" "$DEPS_STAGE/licenses" "$DEPS_STAGE/certs"

# jq: 官方静态二进制
__jq="$(dl_item jq)"
cp "$__jq" "$DEPS_STAGE/bin/jq"
chmod 755 "$DEPS_STAGE/bin/jq"
curl -fsSL --retry 3 --connect-timeout 15 -o "$DEPS_STAGE/licenses/base-jq-COPYING" \
  https://raw.githubusercontent.com/jqlang/jq/jq-1.8.2/COPYING || log_warn "jq COPYING 下载失败"

# zstd
__zstd="$(dl_item zstd)"
__src="$(extract_src "$__zstd" 'zstd-*')"
make -C "$__src" -s -j"$JOBS" zstd
[ -f "$__src/programs/zstd" ] || die "zstd 构建产物缺失"
cp "$__src/programs/zstd" "$DEPS_STAGE/bin/zstd"
chmod 755 "$DEPS_STAGE/bin/zstd"
cp "$__src/LICENSE" "$DEPS_STAGE/licenses/base-zstd-LICENSE"

# xz
__xz="$(dl_item xz)"
__src="$(extract_src "$__xz" 'xz-*')"
(
  cd "$__src"
  ./configure --disable-shared --disable-nls --quiet
  make -s -j"$JOBS"
)
[ -f "$__src/src/xz/xz" ] || die "xz 构建产物缺失"
cp "$__src/src/xz/xz" "$DEPS_STAGE/bin/xz"
chmod 755 "$DEPS_STAGE/bin/xz"
cp "$__src/COPYING" "$DEPS_STAGE/licenses/base-xz-COPYING"

# gzip
__gzip="$(dl_item gzip)"
__src="$(extract_src "$__gzip" 'gzip-*')"
(
  cd "$__src"
  ./configure --disable-nls --quiet
  make -s -j"$JOBS"
)
cp "$__src/gzip" "$DEPS_STAGE/bin/gzip"
chmod 755 "$DEPS_STAGE/bin/gzip"
cp "$__src/COPYING" "$DEPS_STAGE/licenses/base-gzip-COPYING"

# tar
__tar="$(dl_item tar)"
__src="$(extract_src "$__tar" 'tar-*')"
(
  cd "$__src"
  MAKEINFO=true ./configure --disable-nls --quiet
  MAKEINFO=true make -s -j"$JOBS"
)
cp "$__src/src/tar" "$DEPS_STAGE/bin/tar"
chmod 755 "$DEPS_STAGE/bin/tar"
cp "$__src/COPYING" "$DEPS_STAGE/licenses/base-tar-COPYING"

# unzip
__unzip="$(dl_item unzip)"
__src="$(extract_src "$__unzip" 'unzip*')"
make -C "$__src" -s -f unix/Makefile generic
cp "$__src/unzip" "$DEPS_STAGE/bin/unzip"
chmod 755 "$DEPS_STAGE/bin/unzip"
cp "$__src/LICENSE" "$DEPS_STAGE/licenses/base-unzip-LICENSE"

# openssl: 静态库 + openssl CLI，供 curl 静态链接
__openssl="$(dl_item openssl)"
__src="$(extract_src "$__openssl" 'openssl-*')"
(
  cd "$__src"
  ./config --prefix="$TMP/openssl" --openssldir=/etc/ssl --libdir=lib no-shared no-tests
  make -s -j"$JOBS"
  make -s install_sw
)
cp "$TMP/openssl/bin/openssl" "$DEPS_STAGE/bin/openssl"
chmod 755 "$DEPS_STAGE/bin/openssl"
cp "$__src/LICENSE.txt" "$DEPS_STAGE/licenses/base-openssl-LICENSE.txt"

# curl: 静态链接上面的 openssl，bin/curl 用 wrapper 指定随包 CA 与真实二进制
__curl="$(dl_item curl)"
__src="$(extract_src "$__curl" 'curl-*')"
(
  cd "$__src"
  ./configure --prefix="$TMP/curl" --disable-shared --enable-static \
    --with-openssl="$TMP/openssl" --without-zlib --without-brotli --without-zstd \
    --without-libpsl --without-libidn2 --without-nghttp2 --without-libssh2 \
    --disable-ldap --disable-ldaps --disable-manual --quiet
  make -s -j"$JOBS"
)
cp "$__src/src/curl" "$DEPS_STAGE/libexec/curl"
chmod 755 "$DEPS_STAGE/libexec/curl"
cp "$__src/COPYING" "$DEPS_STAGE/licenses/base-curl-COPYING"
if [ -f /etc/ssl/certs/ca-certificates.crt ]; then
  cp /etc/ssl/certs/ca-certificates.crt "$DEPS_STAGE/certs/ca-certificates.crt"
else
  log_warn "未找到系统 CA 证书束 /etc/ssl/certs/ca-certificates.crt"
fi
cat > "$DEPS_STAGE/bin/curl" <<'SH'
#!/bin/sh
D="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
if [ -z "${CURL_CA_BUNDLE:-}" ] && [ -f "$D/certs/ca-certificates.crt" ]; then
  CURL_CA_BUNDLE="$D/certs/ca-certificates.crt"
  export CURL_CA_BUNDLE
fi
exec "$D/libexec/curl" "$@"
SH
chmod 755 "$DEPS_STAGE/bin/curl"

log_info "base installed: jq curl openssl tar gzip xz zstd unzip ($DEPS_ARCH)"
