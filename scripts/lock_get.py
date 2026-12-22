#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""从 manifest/versions.lock.json 读取组件锁定信息。
用法: lock_get.py COMPONENT ARCH FIELD
FIELD: version | url | sha256 | file
"""
import json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def main():
    if len(sys.argv) != 4:
        print("用法: lock_get.py COMPONENT ARCH FIELD", file=sys.stderr)
        return 2
    comp_id, arch, field = sys.argv[1], sys.argv[2], sys.argv[3]
    with open(os.path.join(ROOT, "manifest", "versions.lock.json"), "r", encoding="utf-8") as f:
        lock = json.load(f)
    comps = lock.get("components", {})
    if comp_id not in comps:
        print("未知组件: %s" % comp_id, file=sys.stderr)
        return 3
    comp = comps[comp_id]
    items = comp.get("items") or []
    if not items:
        print("组件 %s 缺少 items" % comp_id, file=sys.stderr)
        return 3
    item = items[0]
    if field == "version":
        val = comp.get("version") or item.get("version")
    elif field in ("url", "sha256", "file"):
        archives = item.get("archives") or {}
        if arch not in archives:
            print("组件 %s 未锁定架构 %s" % (comp_id, arch), file=sys.stderr)
            return 3
        val = archives[arch].get(field)
    else:
        print("未知字段: %s" % field, file=sys.stderr)
        return 2
    if not val:
        print("组件 %s 字段 %s/%s 未锁定（unpinned）" % (comp_id, arch, field), file=sys.stderr)
        return 3
    print(val)
    return 0

if __name__ == "__main__":
    sys.exit(main())
