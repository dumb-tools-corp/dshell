#!/usr/bin/env python3
"""Per-region wallpaper contrast analyzer for Quickshell (Bar modules & Desktop folders).

Samples the active wallpaper image directly (NEVER the composited screen, so bar text
and icons can never create feedback oscillation). Matches awww's `crop:center` fit on
the target monitor, caches a tiny downscaled RGB PPM in /tmp keyed by wallpaper
identity + aspect ratio, and analyzes arbitrary screen-space rectangles in ~2-5ms.

Usage:
  wallpaper_contrast.py --spec '<json>'
  echo '<json>' | wallpaper_contrast.py
  wallpaper_contrast.py --cache-file <monitor>

Input JSON:
  {
    "monitor": "eDP-1",
    "screenW": 1600,
    "screenH": 900,
    "regions": [
      {"id": "bar:ws", "x": 0, "y": 0, "w": 115, "h": 26},
      ...
    ]
  }
"""
from __future__ import annotations

import glob
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys

try:
    from PIL import Image, ImageOps
    HAS_PIL = True
except Exception:
    HAS_PIL = False


def luma_cache_dir() -> str:
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    if runtime:
        d = os.path.join(runtime, "qs-wp-luma")
    else:
        d = f"/tmp/qs-wp-luma-{os.getuid()}"
    os.makedirs(d, mode=0o700, exist_ok=True)
    return d


def find_awww_cache_file(monitor: str) -> str:
    base = os.path.expanduser("~/.cache/awww")
    if not os.path.isdir(base):
        return ""
    candidates = []
    for entry in os.listdir(base):
        sub = os.path.join(base, entry)
        if not os.path.isdir(sub):
            continue
        if monitor:
            p = os.path.join(sub, monitor)
            if os.path.isfile(p):
                candidates.append((os.path.getmtime(p), p))
        else:
            for fn in os.listdir(sub):
                p = os.path.join(sub, fn)
                if os.path.isfile(p):
                    candidates.append((os.path.getmtime(p), p))
    if not candidates and monitor:
        # Fallback to any monitor cache file if requested monitor wasn't found
        return find_awww_cache_file("")
    candidates.sort(reverse=True)
    return candidates[0][1] if candidates else ""


def parse_path_from_awww_cache(cache_path: str) -> str:
    if not cache_path or not os.path.isfile(cache_path):
        return ""
    try:
        raw = open(cache_path, "rb").read()
    except OSError:
        return ""
    # Extract printable strings that look like absolute image paths
    for m in re.finditer(rb"(/[^\x00-\x1f\x7f]+)", raw):
        try:
            cand = m.group(1).decode("utf-8", "ignore").strip()
        except Exception:
            continue
        if os.path.isfile(cand):
            return os.path.realpath(cand)
    return ""


def resolve_wallpaper(monitor: str) -> str:
    # 1. Fast direct read from awww cache file (~0.1ms, no IPC spawn)
    cf = find_awww_cache_file(monitor)
    p = parse_path_from_awww_cache(cf)
    if p:
        return p

    # 2. Fallback to `awww query` / `swww query`
    for tool in ("awww", "swww"):
        if not shutil.which(tool):
            continue
        try:
            out = subprocess.check_output([tool, "query"], stderr=subprocess.DEVNULL, text=True, timeout=1.5)
        except Exception:
            continue
        fallback = ""
        for ln in out.splitlines():
            if "image: " not in ln:
                continue
            img_path = ln.split("image: ", 1)[1].strip()
            real = os.path.realpath(img_path) if os.path.exists(img_path) else img_path
            if monitor and (f": {monitor}:" in ln or ln.startswith(f"{monitor}:")):
                return real
            if not fallback and os.path.isfile(real):
                fallback = real
        if fallback:
            return fallback
    return ""


def parse_ppm(data: bytes) -> tuple[int, int, bytes]:
    idx = 0
    n = len(data)
    tokens = []
    while len(tokens) < 4 and idx < n:
        c = data[idx]
        if c in (9, 10, 13, 32):
            idx += 1
            continue
        if c == 35:  # '#' comment
            while idx < n and data[idx] != 10:
                idx += 1
            continue
        start = idx
        while idx < n and data[idx] not in (9, 10, 13, 32, 35):
            idx += 1
        tokens.append(data[start:idx])
    if len(tokens) < 4 or tokens[0] != b"P6":
        return 0, 0, b""
    if idx < n and data[idx] in (9, 10, 13, 32):
        idx += 1
    return int(tokens[1]), int(tokens[2]), data[idx:]


def prune_old_caches(keep_path: str) -> None:
    try:
        files = glob.glob(os.path.join(luma_cache_dir(), "*.ppm"))
        if len(files) <= 10:
            return
        files.sort(key=lambda p: os.path.getmtime(p), reverse=True)
        for old in files[8:]:
            if old != keep_path:
                try:
                    os.remove(old)
                except OSError:
                    pass
    except Exception:
        pass


def load_wallpaper_rgb(wp_path: str, cw: int, ch: int) -> tuple[int, int, bytes, str]:
    st = os.stat(wp_path)
    raw_key = f"{wp_path}|{st.st_size}|{st.st_mtime_ns}|{cw}x{ch}".encode("utf-8", "replace")
    key = hashlib.sha256(raw_key).hexdigest()[:20]
    cache_path = os.path.join(luma_cache_dir(), f"{key}.ppm")

    if os.path.isfile(cache_path) and os.path.getsize(cache_path) > cw * ch * 3:
        try:
            pw, ph, rgb = parse_ppm(open(cache_path, "rb").read())
            if pw == cw and ph == ch and len(rgb) >= cw * ch * 3:
                return pw, ph, rgb, key
        except Exception:
            pass

    rgb = b""
    if HAS_PIL:
        try:
            with Image.open(wp_path) as im:
                im = ImageOps.exif_transpose(im)
                if im.mode != "RGB":
                    im = im.convert("RGB")
                fitted = ImageOps.fit(im, (cw, ch), method=Image.Resampling.BILINEAR, centering=(0.5, 0.5))
                rgb = fitted.tobytes()
        except Exception:
            rgb = b""

    if len(rgb) < cw * ch * 3:
        magick = shutil.which("magick") or shutil.which("convert")
        if magick:
            try:
                proc = subprocess.run(
                    [
                        magick,
                        wp_path + "[0]",
                        "-auto-orient",
                        "-resize", f"{cw}x{ch}^",
                        "-gravity", "center",
                        "-extent", f"{cw}x{ch}",
                        "-depth", "8",
                        "ppm:-",
                    ],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    timeout=5,
                    check=True,
                )
                pw, ph, parsed = parse_ppm(proc.stdout)
                if pw == cw and ph == ch and len(parsed) >= cw * ch * 3:
                    rgb = parsed
            except Exception:
                rgb = b""

    if len(rgb) < cw * ch * 3:
        return 0, 0, b"", key

    # Save atomic PPM cache so subsequent layout/folder queries take ~2ms
    tmp = f"{cache_path}.{os.getpid()}.tmp"
    try:
        header = f"P6\n{cw} {ch}\n255\n".encode("ascii")
        with open(tmp, "wb") as f:
            f.write(header)
            f.write(rgb[: cw * ch * 3])
        os.replace(tmp, cache_path)
        prune_old_caches(cache_path)
    except OSError:
        try:
            if os.path.exists(tmp):
                os.remove(tmp)
        except OSError:
            pass

    return cw, ch, rgb[: cw * ch * 3], key


def analyze_region(rgb: bytes, cw: int, ch: int, sw: float, sh: float, rx: float, ry: float, rw: float, rh: float) -> dict:
    sx = cw / max(1.0, sw)
    sy = ch / max(1.0, sh)

    x0 = max(0, min(cw - 1, int(rx * sx)))
    y0 = max(0, min(ch - 1, int(ry * sy)))
    x1 = max(x0 + 1, min(cw, int(round((rx + max(1.0, rw)) * sx))))
    y1 = max(y0 + 1, min(ch, int(round((ry + max(1.0, rh)) * sy))))

    lumas = []
    whites = []
    luma_sum = 0.0
    mid_x = (x0 + x1) / 2.0
    left_sum = 0.0
    left_cnt = 0
    right_sum = 0.0
    right_cnt = 0

    for y in range(y0, y1):
        row_off = y * cw * 3
        for x in range(x0, x1):
            o = row_off + x * 3
            r = rgb[o]
            g = rgb[o + 1]
            b = rgb[o + 2]
            luma = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0
            white = (r if r < g else g)
            if b < white:
                white = b
            lumas.append(luma)
            whites.append(white / 255.0)
            luma_sum += luma
            if x < mid_x:
                left_sum += luma
                left_cnt += 1
            else:
                right_sum += luma
                right_cnt += 1

    m = len(lumas)
    if m == 0:
        return {"isLight": False, "score": 0.1, "luma": 0.1, "spread": 0.0, "busy": False, "split": False}

    lumas.sort()
    whites.sort()
    med_luma = lumas[m // 2]
    mean_luma = luma_sum / m
    med_white = whites[m // 2]
    p15 = lumas[int(m * 0.15)]
    p85 = lumas[int(m * 0.85)]
    spread = p85 - p15

    # Weighted brightness + whiteness score. Uses mean + median so 50/50 regions are stable.
    score = 0.55 * mean_luma + 0.25 * med_luma + 0.20 * med_white
    is_light = score >= 0.48

    # Detect stark dual-polarity background (e.g., black left / white right split) where
    # no single solid text color can remain legible across the whole module width.
    left_avg = (left_sum / left_cnt) if left_cnt > 0 else mean_luma
    right_avg = (right_sum / right_cnt) if right_cnt > 0 else mean_luma
    seam_split = (abs(left_avg - right_avg) > 0.40) and (min(left_avg, right_avg) < 0.34) and (max(left_avg, right_avg) > 0.66)
    extreme_split = (p15 < 0.26) and (p85 > 0.74)
    is_split = seam_split or extreme_split
    is_busy = (not is_split) and (spread > 0.24)

    return {
        "isLight": is_light,
        "score": round(score, 3),
        "luma": round(mean_luma, 3),
        "spread": round(spread, 3),
        "busy": is_busy,
        "split": is_split,
    }


def main() -> None:
    if len(sys.argv) >= 2 and sys.argv[1] == "--cache-file":
        mon = sys.argv[2] if len(sys.argv) >= 3 else ""
        print(find_awww_cache_file(mon))
        return

    raw = ""
    if len(sys.argv) >= 3 and sys.argv[1] == "--spec":
        raw = sys.argv[2]
    else:
        raw = sys.stdin.read()

    try:
        spec = json.loads(raw or "{}")
    except Exception:
        print(json.dumps({"ok": False, "error": "invalid json"}))
        return

    monitor = str(spec.get("monitor") or "")
    sw = max(100.0, float(spec.get("screenW") or 1600))
    sh = max(100.0, float(spec.get("screenH") or 900))
    regions = spec.get("regions") or []

    override_wp = str(spec.get("wallpaper") or "").strip()
    wp = os.path.realpath(override_wp) if (override_wp and os.path.isfile(override_wp)) else resolve_wallpaper(monitor)
    if not wp or not os.path.isfile(wp):
        print(json.dumps({"ok": False, "error": "no wallpaper", "wallpaper": wp}))
        return

    cw = 320
    ch = max(80, int(round(cw * sh / sw)))
    pw, ph, rgb, key = load_wallpaper_rgb(wp, cw, ch)
    if pw == 0 or ph == 0 or not rgb:
        print(json.dumps({"ok": False, "error": "decode failed", "wallpaper": wp}))
        return

    out_regions = {}
    for reg in regions:
        rid = str(reg.get("id") or "")
        if not rid:
            continue
        out_regions[rid] = analyze_region(
            rgb, pw, ph, sw, sh,
            float(reg.get("x") or 0),
            float(reg.get("y") or 0),
            float(reg.get("w") or 1),
            float(reg.get("h") or 1),
        )

    print(json.dumps({
        "ok": True,
        "wallpaper": wp,
        "wallpaperKey": key,
        "regions": out_regions,
    }))


if __name__ == "__main__":
    main()
