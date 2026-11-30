#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 overlay 里的登录页叠加上游 GxxkX-carkey_wear 源码上，并打通路由。"""
import os
import shutil
import sys

BUILDER = os.path.abspath(os.path.dirname(__file__))
# 上游源码在 builder/ 的上一级（CI 里 checkout 到 workspace 根目录）
ROOT = os.path.abspath(os.path.join(BUILDER, ".."))
OVERLAY = os.path.join(BUILDER, "overlay")


def read(path):
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def write(path, text):
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def copy_overlay():
    copied = []
    for dirpath, _, filenames in os.walk(OVERLAY):
        for name in filenames:
            src = os.path.join(dirpath, name)
            rel = os.path.relpath(src, OVERLAY)
            dst = os.path.join(ROOT, rel)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copyfile(src, dst)
            copied.append(rel)
    print("copied:", copied)


def patch_main():
    path = os.path.join(ROOT, "lib", "main.dart")
    text = read(path)
    if "LoginPage" in text:
        print("main.dart already patched")
        return
    anchor = "import 'app/view/TokenSettings.dart';\n"
    if anchor not in text:
        sys.exit("main.dart: anchor import not found")
    text = text.replace(anchor, anchor + "import 'app/view/LoginPage.dart';\n", 1)
    route_anchor = "'/TokenSettings': (context) => TokenSettings(),"
    if route_anchor not in text:
        sys.exit("main.dart: route anchor not found")
    text = text.replace(
        route_anchor, route_anchor + "\n      '/Login': (context) => LoginPage(),", 1
    )
    write(path, text)
    print("main.dart patched")


def patch_splash():
    path = os.path.join(ROOT, "lib", "app", "view", "Splash.dart")
    text = read(path)
    old = "Navigator.pushReplacementNamed(context, '/TokenSettings')"
    if old not in text:
        print("Splash.dart: nothing to change")
        return
    text = text.replace(old, "Navigator.pushReplacementNamed(context, '/Login')", 1)
    write(path, text)
    print("Splash.dart patched -> /Login")


def main():
    if not os.path.isdir(OVERLAY):
        sys.exit("overlay dir missing")
    copy_overlay()
    patch_main()
    patch_splash()
    print("done")


if __name__ == "__main__":
    main()
