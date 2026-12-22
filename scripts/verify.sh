#!/usr/bin/env bash
# 校验依赖包：SHA256SUMS、MANIFEST.json、二进制存在性/可执行、ELf 架构与动态库、许可证目录。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck disable=SC1091
. "$ROOT/scripts/lib.sh"

usage() {
  printf '用法: %s <bundle.tar.gz|bundle-dir>\n' "$(basename "$0")" >&2
}

TARGET=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    -h | --help) usage; exit 0 ;;
    -*) log_error "未知参数: $1"; usage; exit 2 ;;
    *) [ -z "$TARGET" ] || { usage; exit 2; }; TARGET=$1; shift ;;
  esac
done
[ -n "$TARGET" ] || { usage; exit 2; }
need_cmd python3
need_cmd tar

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/otoolkit-deps-verify.XXXXXX")"
cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT HUP INT TERM

if [ -d "$TARGET" ]; then
  BUNDLE="$(cd "$TARGET" && pwd)"
elif [ -f "$TARGET" ]; then
  tar -xzf "$TARGET" -C "$TMP_DIR" || die "解压失败: $TARGET"
  __first="$(find "$TMP_DIR" -mindepth 1 -maxdepth 1 -type d | awk 'NR==1')"
  if [ -n "$__first" ] && [ "$(find "$TMP_DIR" -mindepth 1 -maxdepth 1 | awk 'END{print NR}')" = "1" ]; then
    BUNDLE="$__first"
  else
    BUNDLE="$TMP_DIR"
  fi
else
  die "目标不存在: $TARGET"
fi

for __need in MANIFEST.json SHA256SUMS bin licenses; do
  [ -e "$BUNDLE/$__need" ] || die "bundle 缺少必要项: $__need"
done
[ -d "$BUNDLE/bin" ] || die "bundle 缺少 bin/ 目录（应为目录）"

if command -v sha256sum >/dev/null 2>&1; then
  ( cd "$BUNDLE" && sha256sum -c SHA256SUMS >/dev/null ) || die "SHA256SUMS 校验失败"
elif command -v shasum >/dev/null 2>&1; then
  ( cd "$BUNDLE" && shasum -a 256 -c SHA256SUMS >/dev/null ) || die "SHA256SUMS 校验失败"
else
  die "缺少 sha256sum / shasum，无法校验"
fi

BINLIST="$TMP_DIR/bins.txt"
if ! python3 - "$BUNDLE/MANIFEST.json" > "$BINLIST" <<'PY'
import json, sys
p = sys.argv[1]
try:
    with open(p, "r", encoding="utf-8") as f:
        d = json.load(f)
except Exception as e:
    print("MANIFEST.json 解析失败: %s" % e, file=sys.stderr)
    sys.exit(1)
errs = []
for k in ("schema", "name", "version", "os", "arch", "components"):
    if k not in d:
        errs.append("缺少字段: %s" % k)
if d.get("os") != "linux":
    errs.append("os 必须为 linux")
if d.get("arch") not in ("amd64", "arm64"):
    errs.append("arch 必须为 amd64 或 arm64")
comps = d.get("components")
if not isinstance(comps, list) or not comps:
    errs.append("components 必须为非空数组")
else:
    for c in comps:
        if not isinstance(c, dict) or not c.get("id"):
            errs.append("component 缺少 id")
            continue
        bins = c.get("binaries")
        if not isinstance(bins, list) or not bins:
            errs.append("component %s 缺少 binaries" % c.get("id"))
            continue
        for b in bins:
            print(b)
if errs:
    for e in errs:
        print("MANIFEST 错误: %s" % e, file=sys.stderr)
    sys.exit(1)
PY
then
  die "MANIFEST.json 校验失败"
fi

ARCH="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1], encoding="utf-8"))["arch"])' "$BUNDLE/MANIFEST.json")"
while IFS= read -r __bin; do
  [ -n "$__bin" ] || continue
  __path="$BUNDLE/$__bin"
  if [ ! -f "$__path" ] || [ ! -x "$__path" ]; then
    die "MANIFEST 列出的二进制不存在或不可执行: $__bin"
  fi
  if command -v file >/dev/null 2>&1; then
    __desc="$(file -b "$__path" 2>/dev/null || true)"
    case "$__desc" in
      *ELF*)
        case "$ARCH" in
          amd64) case "$__desc" in *x86-64*) ;; *) die "架构不匹配(期望 amd64): $__bin ($__desc)" ;; esac ;;
          arm64) case "$__desc" in *aarch64* | *"ARM aarch64"*) ;; *) die "架构不匹配(期望 arm64): $__bin ($__desc)" ;; esac ;;
        esac
        if command -v ldd >/dev/null 2>&1; then
          if ldd "$__path" 2>&1 | grep -q 'not found'; then
            die "存在缺失动态库: $__bin"
          fi
        fi
        ;;
    esac
  fi
done < "$BINLIST"

__lic="$(find "$BUNDLE/licenses" -type f 2>/dev/null | awk 'NR==1')"
[ -n "$__lic" ] || die "licenses/ 目录为空"
log_ok() { printf '[ OK ] %s\n' "$*" >&2; }
log_ok "verify ok: $(basename "$BUNDLE")"
