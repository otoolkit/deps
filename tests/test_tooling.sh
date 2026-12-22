#!/usr/bin/env bash
# 依赖仓库自身工具链自测（不依赖真实二进制）。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/otoolkit-deps-test.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

bash "$ROOT/scripts/validate.sh" >/dev/null || fail "validate.sh"

# 构造一个最小 bundle：用 shell 脚本模拟客户端，验证打包/校验链路
B="$TMP/otoolkit-deps-v0.0.0-test-linux-amd64"
mkdir -p "$B/bin" "$B/lib" "$B/licenses"
cat > "$B/MANIFEST.json" <<'JSON'
{
  "schema": 1,
  "name": "otoolkit-deps",
  "version": "0.0.0-test",
  "os": "linux",
  "arch": "amd64",
  "libc": "glibc>=2.28",
  "components": [
    {"id": "base", "version": "test", "binaries": ["bin/jq"]}
  ]
}
JSON
cat > "$B/bin/jq" <<'SH'
#!/usr/bin/env bash
printf 'jq-test 0.0.0\n'
SH
chmod +x "$B/bin/jq"
printf 'test license\n' > "$B/licenses/README.md"

TARBALL="$(bash "$ROOT/scripts/package.sh" "$B" -o "$TMP/dist" 2>/dev/null)"
[ -f "$TARBALL" ] || fail "package.sh 未生成压缩包"
[ -f "$TARBALL.sha256" ] || fail "package.sh 未生成 .sha256"
bash "$ROOT/scripts/verify.sh" "$TARBALL" >/dev/null 2>&1 || fail "verify.sh 对合法包失败"

# 篡改后必须校验失败
cp -R "$B" "$TMP/tampered"
printf '# tampered\n' >> "$TMP/tampered/bin/jq"
if bash "$ROOT/scripts/verify.sh" "$TMP/tampered" >/dev/null 2>&1; then
  fail "verify.sh 未发现内容篡改"
fi

# 清单合法性：未知组件引用必须失败
cp -R "$ROOT/manifest" "$TMP/manifest"
python3 - "$TMP/manifest/components.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p, encoding="utf-8"))
d["toolboxes"]["mysql"].append("no-such-component")
json.dump(d, open(p, "w", encoding="utf-8"))
PY
if python3 - "$ROOT" "$TMP/manifest" <<'PY' >/dev/null 2>&1
import json, os, sys
# 直接复用 validate_manifest 的核心检查，但指向临时 manifest 目录
root, mdir = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, "scripts"))
import validate_manifest
validate_manifest.MANIFEST = mdir
sys.exit(validate_manifest.main())
PY
then
  fail "validate_manifest.py 未发现未知组件引用"
fi

bash "$ROOT/scripts/build.sh" --help >/dev/null || fail "build.sh --help"
bash "$ROOT/scripts/build.sh" --list >/dev/null || fail "build.sh --list"

printf 'tooling tests passed\n'
