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

# lock_get.py: helm 锁定信息
[ "$(python3 "$ROOT/scripts/lock_get.py" helm amd64 version)" = "v3.22.2" ] || fail "lock_get.py helm version"
[ "$(python3 "$ROOT/scripts/lock_get.py" helm arm64 file)" = "helm-v3.22.2-linux-arm64.tar.gz" ] || fail "lock_get.py helm file"
[ "$(python3 "$ROOT/scripts/lock_get.py" k8s amd64 version)" = "v1.38.0" ] || fail "lock_get.py k8s version"
[ "$(python3 "$ROOT/scripts/lock_get.py" etcd arm64 sha256)" = "f213bf7cad661ff125d07dae8f9453425861a214e27946eab7d71babba20b9db" ] || fail "lock_get.py etcd sha256"
[ "$(python3 "$ROOT/scripts/lock_get.py" prometheus amd64 file)" = "prometheus-3.17.0.linux-amd64.tar.gz" ] || fail "lock_get.py prometheus file"
[ "$(python3 "$ROOT/scripts/lock_get.py" pgsql amd64 version)" = "19.0" ] || fail "lock_get.py pgsql version"
[ "$(python3 "$ROOT/scripts/lock_get.py" pgsql arm64 sha256)" = "a89fd70efbad6a08c7dbed8d4872e3af30170d9e5ca9dc7906523be95b4e692d" ] || fail "lock_get.py pgsql sha256"
[ "$(python3 "$ROOT/scripts/lock_get.py" redis arm64 version)" = "9.2.2" ] || fail "lock_get.py redis version"
[ "$(python3 "$ROOT/scripts/lock_get.py" redis amd64 file)" = "valkey-9.2.2.tar.gz" ] || fail "lock_get.py redis file"
[ "$(python3 "$ROOT/scripts/lock_get.py" redis arm64 sha256)" = "3f9c5968701a17f16497f77396e2d1ea658c65533a455a0584d7d93fb6c072c8" ] || fail "lock_get.py redis sha256"
[ "$(python3 "$ROOT/scripts/lock_get.py" base amd64 file jq)" = "jq-linux-amd64" ] || fail "lock_get.py base jq file"
[ "$(python3 "$ROOT/scripts/lock_get.py" base arm64 version zstd)" = "1.6.0" ] || fail "lock_get.py base zstd version"
[ "$(python3 "$ROOT/scripts/lock_get.py" base amd64 sha256 openssl)" = "809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03" ] || fail "lock_get.py base openssl sha256"
[ "$(python3 "$ROOT/scripts/lock_get.py" mysql arm64 sha256)" = "6531bb50f64c986a2abdab6b647cbd553e8740b3e5d3867f5415e33568879fc9" ] || fail "lock_get.py mysql sha256"
[ "$(python3 "$ROOT/scripts/lock_get.py" nginx amd64 version nginx)" = "1.30.9" ] || fail "lock_get.py nginx version"

# make_manifest.py: 用模拟 stage 生成 MANIFEST
S="$TMP/stage"
mkdir -p "$S/bin" "$S/licenses"
printf '#!/bin/sh\nexit 0\n' > "$S/bin/helm"
chmod +x "$S/bin/helm"
python3 "$ROOT/scripts/make_manifest.py" --stage "$S" --arch arm64 --components helm 2>/dev/null || fail "make_manifest.py"
python3 - "$S/MANIFEST.json" <<'PY' || fail "make_manifest 输出内容错误"
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["arch"] == "arm64"
assert d["components"][0]["id"] == "helm"
assert d["components"][0]["version"] == "v3.22.2"
assert d["components"][0]["binaries"] == ["bin/helm"]
PY
S2="$TMP/stage-missing"
mkdir -p "$S2/bin" "$S2/licenses"
if python3 "$ROOT/scripts/make_manifest.py" --stage "$S2" --arch amd64 --components helm >/dev/null 2>&1; then
  fail "make_manifest.py 未发现缺失二进制"
fi

printf 'tooling tests passed\n'
