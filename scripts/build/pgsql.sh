#!/usr/bin/env bash
# pgsql 组件构建配方：下载 PostgreSQL 官方源码包，校验 sha256，在 Linux 上编译客户端工具。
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

VER="$(python3 "$ROOT/scripts/lock_get.py" pgsql "$DEPS_ARCH" version)"
URL="$(python3 "$ROOT/scripts/lock_get.py" pgsql "$DEPS_ARCH" url)"
SHA="$(python3 "$ROOT/scripts/lock_get.py" pgsql "$DEPS_ARCH" sha256)"
FILE="$(python3 "$ROOT/scripts/lock_get.py" pgsql "$DEPS_ARCH" file)"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/deps-pgsql.XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT HUP INT TERM

log_info "download postgresql $VER ($DEPS_ARCH): $URL"
curl -fsSL --retry 3 --connect-timeout 15 -o "$TMP/$FILE" "$URL" || die "下载失败: $URL"
ACTUAL="$(sha256_file "$TMP/$FILE")"
[ "$ACTUAL" = "$SHA" ] || die "sha256 不匹配: 期望 $SHA 实际 $ACTUAL"
log_info "sha256 ok: $SHA"

tar -xjf "$TMP/$FILE" -C "$TMP"
SRC="$(find "$TMP" -mindepth 1 -maxdepth 1 -type d -name 'postgresql-*' | awk 'NR==1')"
[ -n "$SRC" ] || die "源码包结构异常: 未找到 postgresql-* 目录"

JOBS="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)"
log_info "configure + build postgresql (static libpq, no readline/zlib/icu/ldap/openssl, jobs=$JOBS)"
(
  cd "$SRC"
  ./configure --prefix="$TMP/prefix" --without-readline --without-zlib --without-icu \
    --without-ldap --without-libxml --without-openssl --without-perl --without-python \
    --without-tcl --disable-shared --disable-nls --quiet
  make -s -j"$JOBS"
)

mkdir -p "$DEPS_STAGE/bin" "$DEPS_STAGE/licenses"
for __tool in psql pg_dump pg_restore pg_basebackup; do
  case "$__tool" in
    psql) __src="$SRC/src/bin/psql/psql" ;;
    pg_dump | pg_restore) __src="$SRC/src/bin/pg_dump/$__tool" ;;
    pg_basebackup) __src="$SRC/src/bin/pg_basebackup/pg_basebackup" ;;
  esac
  [ -f "$__src" ] || die "构建产物缺失: $__src"
  cp "$__src" "$DEPS_STAGE/bin/$__tool"
  chmod 755 "$DEPS_STAGE/bin/$__tool"
done
if [ -f "$SRC/COPYRIGHT" ]; then
  cp "$SRC/COPYRIGHT" "$DEPS_STAGE/licenses/pgsql-COPYRIGHT"
else
  log_warn "源码包内未找到 COPYRIGHT"
fi
log_info "pgsql installed: psql/pg_dump/pg_restore/pg_basebackup ($VER, $DEPS_ARCH)"
