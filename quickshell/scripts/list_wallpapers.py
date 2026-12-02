#!/usr/bin/env python3
"""Fast wallpaper scanner & persistent thumbnail cache for Quickshell Launcher.

Mirrors wallpicker.c / dtheme caching strategy:
- Stores pre-scaled 320x180 JPEG thumbnails in ~/.cache/quickshell-wallthumbs/
  keyed by sha256(real_path | size | mtime_ns).
- `list` returns immediately using cached thumbnails and spawns a detached
  background `--precache` pass for any uncached images.
- `precache` generates missing thumbnails in parallel at low CPU priority and
  prunes orphaned cache files.
"""

from __future__ import annotations

import concurrent.futures
import hashlib
import json
import os
import random
import shutil
import subprocess
import sys

QT_NATIVE_EXTS = {".png", ".jpg", ".jpeg", ".bmp", ".gif"}
CONVERT_EXTS = {".webp", ".avif", ".qoi"}
EXTS = QT_NATIVE_EXTS | CONVERT_EXTS


def cache_dir() -> str:
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    d = os.path.join(base, "quickshell-wallthumbs")
    os.makedirs(d, exist_ok=True)
    return d


def thumb_path_for(real_path: str, st: os.stat_result) -> str:
    raw = f"{real_path}|{st.st_size}|{st.st_mtime_ns}".encode("utf-8", "replace")
    key = hashlib.sha256(raw).hexdigest()[:20]
    return os.path.join(cache_dir(), f"{key}.jpg")


def build_one_thumb(args: tuple[str, str]) -> bool:
    real_path, out_path = args
    if os.path.isfile(out_path) and os.path.getsize(out_path) > 0:
        return True
    tmp_path = f"{out_path}.{os.getpid()}.tmp"
    magick = shutil.which("magick")
    ffmpeg = shutil.which("ffmpeg")
    try:
        if magick:
            subprocess.run(
                [
                    magick,
                    real_path + "[0]",
                    "-auto-orient",
                    "-thumbnail", "320x180^",
                    "-gravity", "center",
                    "-extent", "320x180",
                    "-strip",
                    "-quality", "84",
                    "jpeg:" + tmp_path,
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=8,
                check=False,
            )
        elif ffmpeg:
            subprocess.run(
                [
                    ffmpeg, "-y", "-v", "error", "-i", real_path,
                    "-vf", "scale=320:180:force_original_aspect_ratio=increase,crop=320:180",
                    "-frames:v", "1", "-q:v", "4", "-f", "image2", "-vcodec", "mjpeg", tmp_path,
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=8,
                check=False,
            )
        if os.path.isfile(tmp_path) and os.path.getsize(tmp_path) > 0:
            os.replace(tmp_path, out_path)
            return True
    except Exception:
        pass
    try:
        if os.path.exists(tmp_path):
            os.remove(tmp_path)
    except OSError:
        pass
    return False


def get_active_wallpaper() -> str:
    try:
        out = subprocess.check_output(["awww", "query"], stderr=subprocess.DEVNULL, text=True, timeout=2)
        for ln in out.splitlines():
            if "image: " in ln:
                p = ln.split("image: ", 1)[1].strip()
                return os.path.realpath(p) if os.path.exists(p) else p
    except Exception:
        pass
    return ""


def scan_dir(root_dir: str) -> list[tuple[str, str, str, os.stat_result]]:
    found: list[tuple[str, str, str, os.stat_result]] = []
    seen: set[str] = set()
    if not os.path.isdir(root_dir):
        return found

    for cur_root, dirs, files in os.walk(root_dir):
        rel = os.path.relpath(cur_root, root_dir)
        depth = 0 if rel == "." else rel.count(os.sep) + 1
        dirs[:] = [d for d in dirs if not d.startswith(".")] if depth < 2 else []
        for fn in files:
            if fn.startswith("."):
                continue
            ext = os.path.splitext(fn)[1].lower()
            if ext not in EXTS:
                continue
            full = os.path.join(cur_root, fn)
            real = os.path.realpath(full)
            if real in seen:
                continue
            try:
                st = os.stat(real)
            except OSError:
                continue
            seen.add(real)
            found.append((fn, real, ext, st))

    found.sort(key=lambda x: x[0].lower())
    return found


def spawn_background_precache(raw_dir: str) -> None:
    try:
        subprocess.Popen(
            [sys.executable, os.path.abspath(__file__), raw_dir, "precache"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except Exception:
        pass


def main() -> None:
    raw_dir = sys.argv[1] if len(sys.argv) > 1 else "~/Pictures/Wallpapers"
    mode = sys.argv[2] if len(sys.argv) > 2 else "list"
    target = os.path.expanduser(raw_dir)
    entries = scan_dir(target)

    if mode == "random":
        print(random.choice(entries)[1] if entries else "")
        return

    if mode == "precache":
        try:
            os.nice(15)
        except OSError:
            pass
        jobs: list[tuple[str, str]] = []
        valid_names: set[str] = set()
        for _, real, _, st in entries:
            tp = thumb_path_for(real, st)
            valid_names.add(os.path.basename(tp))
            if not (os.path.isfile(tp) and os.path.getsize(tp) > 0):
                jobs.append((real, tp))
        if jobs:
            with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
                list(pool.map(build_one_thumb, jobs))
        # Prune stale thumbnails for deleted/modified wallpapers
        cdir = cache_dir()
        try:
            for name in os.listdir(cdir):
                if name.endswith(".jpg") and name not in valid_names:
                    try:
                        os.remove(os.path.join(cdir, name))
                    except OSError:
                        pass
        except OSError:
            pass
        print(json.dumps({"ok": True, "total": len(entries), "generated": len(jobs)}))
        return

    # Fast `list` path: return cached thumbnails immediately; build missing ones asynchronously
    items: list[dict[str, str]] = []
    missing_any = False
    for fn, real, ext, st in entries:
        tp = thumb_path_for(real, st)
        if os.path.isfile(tp) and os.path.getsize(tp) > 0:
            thumb = tp
        else:
            missing_any = True
            if ext in CONVERT_EXTS:
                # Synchronous only for the few non-Qt formats so they never show blank
                thumb = tp if build_one_thumb((real, tp)) else ""
            else:
                thumb = real
        if thumb:
            items.append({"name": fn, "path": real, "thumb": thumb})

    if missing_any:
        spawn_background_precache(raw_dir)

    print(json.dumps({"active": get_active_wallpaper(), "items": items}))


if __name__ == "__main__":
    main()
