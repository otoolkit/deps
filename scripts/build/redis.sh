#!/usr/bin/env bash
# redis 组件构建配方：下载 Valkey 源码包，校验 sha256，在 Linux 上编译 valkey-cli 并提供 redis-cli 兼容入口。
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

VER="$(python3 "$ROOT/scripts/lock_get.py" redis "$DEPS_ARCH" version)"
URL="$(python3 "$ROOT/scripts/lock_get.py" redis "$DEPS_ARCH" url)"
SHA="$(python3 "$ROOT/scripts/lock_get.py" redis "$DEPS_ARCH" sha256)"
FILE="$(python3 "$ROOT/scripts/lock_get.py" redis "$DEPS_ARCH" file)"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/deps-redis.XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT HUP INT TERM

log_info "download valkey $VER ($DEPS_ARCH): $URL"
curl -fsSL --retry 3 --connect-timeout 15 -o "$TMP/$FILE" "$URL" || die "下载失败: $URL"
ACTUAL="$(sha256_file "$TMP/$FILE")"
[ "$ACTUAL" = "$SHA" ] || die "sha256 不匹配: 期望 $SHA 实际 $ACTUAL"
log_info "sha256 ok: $SHA"

tar -xzf "$TMP/$FILE" -C "$TMP"
SRC="$(find "$TMP" -mindepth 1 -maxdepth 1 -type d -name 'valkey-*' | awk 'NR==1')"
[ -n "$SRC" ] || die "源码包结构异常: 未找到 valkey-* 目录"

JOBS="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)"
log_info "build valkey-cli (MALLOC=libc, BUILD_TLS=no, jobs=$JOBS)"
make -C "$SRC/src" -s -j"$JOBS" valkey-cli MALLOC=libc BUILD_TLS=no

CLI="$SRC/src/valkey-cli"
[ -f "$CLI" ] || die "构建产物缺失: $CLI"
mkdir -p "$DEPS_STAGE/bin" "$DEPS_STAGE/licenses"
cp "$CLI" "$DEPS_STAGE/bin/valkey-cli"
chmod 755 "$DEPS_STAGE/bin/valkey-cli"

# redis-cli 兼容入口：默认指向随包的 valkey-cli（BSD-3-Clause）。
cat > "$DEPS_STAGE/bin/redis-cli" <<'SH'
#!/bin/sh
exec "$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/valkey-cli" "$@"
SH
chmod 755 "$DEPS_STAGE/bin/redis-cli"

if [ -f "$SRC/COPYING" ]; then
  cp "$SRC/COPYING" "$DEPS_STAGE/licenses/redis-valkey-COPYING"
else
  log_warn "源码包内未找到 COPYING"
fi
log_info "redis installed: valkey-cli + redis-cli wrapper ($VER, $DEPS_ARCH)"
