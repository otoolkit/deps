#!/usr/bin/env bash
# mysql 组件构建配方：下载 MySQL 官方 Generic Linux tarball，校验 sha256，仅提取客户端与私有运行库。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck disable=SC1091
. "$ROOT/scripts/lib.sh"

[ -n "${DEPS_ARCH:-}" ] || die "缺少 DEPS_ARCH"
[ -n "${DEPS_STAGE:-}" ] || die "缺少 DEPS_STAGE"
need_cmd curl
need_cmd tar
need_cmd python3

VER="$(python3 "$ROOT/scripts/lock_get.py" mysql "$DEPS_ARCH" version)"
URL="$(python3 "$ROOT/scripts/lock_get.py" mysql "$DEPS_ARCH" url)"
SHA="$(python3 "$ROOT/scripts/lock_get.py" mysql "$DEPS_ARCH" sha256)"
FILE="$(python3 "$ROOT/scripts/lock_get.py" mysql "$DEPS_ARCH" file)"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/deps-mysql.XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT HUP INT TERM

log_info "download mysql $VER ($DEPS_ARCH): $URL"
curl -fsSL --retry 3 --connect-timeout 15 -o "$TMP/$FILE" "$URL" || die "下载失败: $URL"
ACTUAL="$(sha256_file "$TMP/$FILE")"
[ "$ACTUAL" = "$SHA" ] || die "sha256 不匹配: 期望 $SHA 实际 $ACTUAL"
log_info "sha256 ok: $SHA"

log_info "extract mysql tarball"
tar -xJf "$TMP/$FILE" -C "$TMP"
rm -f "$TMP/$FILE"
SRC="$(find "$TMP" -mindepth 1 -maxdepth 1 -type d -name 'mysql-*' | awk 'NR==1')"
[ -n "$SRC" ] || die "源码包结构异常: 未找到 mysql-* 目录"

mkdir -p "$DEPS_STAGE/bin" "$DEPS_STAGE/licenses"
for __tool in mysql mysqldump mysqladmin; do
  __src="$SRC/bin/$__tool"
  [ -f "$__src" ] || die "发布包缺少 bin/$__tool"
  cp "$__src" "$DEPS_STAGE/bin/$__tool"
  chmod 755 "$DEPS_STAGE/bin/$__tool"
done
if [ -d "$SRC/lib/private" ]; then
  mkdir -p "$DEPS_STAGE/lib"
  cp -a "$SRC/lib/private" "$DEPS_STAGE/lib/private"
else
  log_warn "发布包内未找到 lib/private"
fi
__lic="$(find "$SRC" -maxdepth 2 -type f \( -iname 'LICENSE*' -o -iname 'COPYING*' \) | awk 'NR==1')"
if [ -n "$__lic" ]; then
  cp "$__lic" "$DEPS_STAGE/licenses/mysql-LICENSE"
else
  log_warn "发布包内未找到 LICENSE"
fi
log_info "mysql installed: mysql/mysqldump/mysqladmin ($VER, $DEPS_ARCH)"
