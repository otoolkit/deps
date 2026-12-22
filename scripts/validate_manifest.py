#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""校验 manifest/ 下三份清单的一致性。"""
import json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST = os.path.join(ROOT, "manifest")

def load(name):
    p = os.path.join(MANIFEST, name)
    with open(p, "r", encoding="utf-8") as f:
        return json.load(f)

def main():
    errors = []
    try:
        comp = load("components.json")
        lock = load("versions.lock.json")
        compat = load("compatibility.json")
    except Exception as e:
        print("manifest 读取失败: %s" % e, file=sys.stderr)
        return 1

    for name, doc in (("components.json", comp), ("versions.lock.json", lock), ("compatibility.json", compat)):
        if doc.get("schema") != 1:
            errors.append("%s: schema 必须为 1" % name)

    comps = comp.get("components", [])
    ids = []
    for c in comps:
        cid = c.get("id")
        if not cid:
            errors.append("components.json: 存在缺少 id 的组件")
            continue
        if cid in ids:
            errors.append("components.json: 组件 id 重复: %s" % cid)
        ids.append(cid)
        if not isinstance(c.get("binaries"), list) or not c.get("binaries"):
            errors.append("components.json: 组件 %s 缺少 binaries" % cid)
        if c.get("status") not in ("active", "optional", "planned"):
            errors.append("components.json: 组件 %s status 非法: %s" % (cid, c.get("status")))
    if not ids:
        errors.append("components.json: components 为空")

    for tb, refs in comp.get("toolboxes", {}).items():
        if not isinstance(refs, list) or not refs:
            errors.append("components.json: toolbox %s 的组件映射为空" % tb)
            continue
        for r in refs:
            if r not in ids:
                errors.append("components.json: toolbox %s 引用了未知组件 %s" % (tb, r))

    for bname, refs in comp.get("bundles", {}).items():
        for r in refs:
            if r not in ids:
                errors.append("components.json: bundle %s 引用了未知组件 %s" % (bname, r))

    lock_comps = lock.get("components", {})
    for cid in ids:
        if cid not in lock_comps:
            errors.append("versions.lock.json: 缺少组件 %s" % cid)
    for cid in lock_comps:
        if cid not in ids:
            errors.append("versions.lock.json: 多出未声明组件 %s" % cid)
        items = lock_comps[cid].get("items")
        if not isinstance(items, list) or not items:
            errors.append("versions.lock.json: 组件 %s 缺少 items" % cid)

    for cid, lc in lock_comps.items():
        if lc.get("status") == "locked":
            items = lc.get("items", [])
            if not lc.get("version"):
                errors.append("versions.lock.json: 已锁定组件 %s 缺少 version" % cid)
            for item in items:
                archives = item.get("archives") or {}
                for arch in ("amd64", "arm64"):
                    if arch not in archives:
                        errors.append("versions.lock.json: 组件 %s 缺少 %s 架构锁定" % (cid, arch))
                        continue
                    for field in ("file", "url", "sha256"):
                        if not archives[arch].get(field):
                            errors.append("versions.lock.json: 组件 %s %s 缺少字段 %s" % (cid, arch, field))

    arches = [a.get("id") for a in compat.get("arches", [])]
    for want in ("amd64", "arm64"):
        if want not in arches:
            errors.append("compatibility.json: 缺少架构 %s" % want)
    if not compat.get("libc", {}).get("primary"):
        errors.append("compatibility.json: 缺少 libc.primary")

    if errors:
        for e in errors:
            print("ERROR: " + e, file=sys.stderr)
        return 1
    print("manifest validation passed: %d components, %d toolboxes, arches=%s" % (len(ids), len(comp.get("toolboxes", {})), ",".join(arches)))
    return 0

if __name__ == "__main__":
    sys.exit(main())
