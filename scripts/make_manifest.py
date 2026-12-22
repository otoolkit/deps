#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""根据装配目录与清单生成 bundle 的 MANIFEST.json。"""
import argparse, json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def load_json(rel):
    with open(os.path.join(ROOT, rel), "r", encoding="utf-8") as f:
        return json.load(f)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stage", required=True)
    ap.add_argument("--arch", required=True, choices=["amd64", "arm64"])
    ap.add_argument("--components", required=True, help="逗号分隔的组件 id")
    args = ap.parse_args()

    comps = load_json("manifest/components.json")
    lock = load_json("manifest/versions.lock.json")
    compat = load_json("manifest/compatibility.json")
    cmap = {c["id"]: c for c in comps["components"]}
    lmap = lock.get("components", {})
    with open(os.path.join(ROOT, "VERSION"), "r", encoding="utf-8") as f:
        repo_ver = f.read().strip()

    ids = [x.strip() for x in args.components.split(",") if x.strip()]
    if not ids:
        print("没有指定组件", file=sys.stderr)
        return 2

    out_comps = []
    for cid in ids:
        if cid not in cmap:
            print("未知组件: %s" % cid, file=sys.stderr)
            return 2
        cmeta = cmap[cid]
        if cmeta.get("status") == "planned":
            print("组件 %s 仍在规划中，不能构建" % cid, file=sys.stderr)
            return 2
        bins = []
        for b in cmeta.get("binaries", []):
            rel = os.path.join("bin", b)
            full = os.path.join(args.stage, rel)
            if not os.path.isfile(full) or not os.access(full, os.X_OK):
                print("组件 %s 缺少可执行文件: %s" % (cid, rel), file=sys.stderr)
                return 1
            bins.append(rel)
        lentry = lmap.get(cid, {})
        ver = lentry.get("version")
        if not ver and lentry.get("items"):
            ver = lentry["items"][0].get("version")
        out_comps.append({"id": cid, "version": ver or "unpinned", "binaries": bins})

    libc = compat.get("libc", {}).get("primary", {}).get("min_glibc", "")
    manifest = {
        "schema": 1,
        "name": "otoolkit-deps",
        "version": repo_ver,
        "os": "linux",
        "arch": args.arch,
        "libc": ("glibc>=" + libc) if libc else "",
        "components": out_comps,
    }
    out = os.path.join(args.stage, "MANIFEST.json")
    with open(out, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("MANIFEST written: %s" % out, file=sys.stderr)
    return 0

if __name__ == "__main__":
    sys.exit(main())
