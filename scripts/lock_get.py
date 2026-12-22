#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""从 manifest/versions.lock.json 读取组件锁定信息。
用法: lock_get.py COMPONENT ARCH FIELD [ITEM]
FIELD: version | url | sha256 | file
ITEM: 可选，多条目组件按 items[].name 精确选择
"""
import json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def main():
    if len(sys.argv) not in (4, 5):
        print("用法: lock_get.py COMPONENT ARCH FIELD [ITEM]", file=sys.stderr)
        return 2
    comp_id, arch, field = sys.argv[1], sys.argv[2], sys.argv[3]
    item_name = sys.argv[4] if len(sys.argv) == 5 else None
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
    if item_name:
        for cand in items:
            if cand.get("name") == item_name:
                item = cand
                break
        else:
            print("组件 %s 缺少条目 %s" % (comp_id, item_name), file=sys.stderr)
            return 3
    if field == "version":
        val = item.get("version") if item_name else (comp.get("version") or item.get("version"))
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
