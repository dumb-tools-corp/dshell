#!/usr/bin/env python3
"""Sample perceived brightness and whiteness behind the top status bar in 3 zones (left, center, right).

Uses grim to capture only the thin top bar strip at 0.25x scale (~30-40ms), then
computes robust median luminance + whiteness per horizontal zone so the bar's own
text/icons (~5% of pixels) never cause feedback oscillation.
"""
import json
import subprocess
import sys


def parse_ppm(data: bytes):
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
    # Skip single whitespace delimiter after maxval
    if idx < n and data[idx] in (9, 10, 13, 32):
        idx += 1
    w = int(tokens[1])
    h = int(tokens[2])
    return w, h, data[idx:]


def analyze_zone(rgb: bytes, w: int, h: int, x0: int, x1: int):
    lumas = []
    whites = []
    # Sample top & bottom edge bands (pure background above/below bar glyphs) plus
    # full strip with median aggregation so sparse foreground text cannot skew results.
    for y in range(h):
        row_off = y * w * 3
        weight = 2 if (y == 0 or y == h - 1) else 1
        for x in range(x0, x1):
            o = row_off + x * 3
            if o + 2 >= len(rgb):
                break
            r = rgb[o]
            g = rgb[o + 1]
            b = rgb[o + 2]
            # Perceptual sRGB luma (BT.709)
            luma = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0
            # Whiteness (minimum channel: high on white / pale / desaturated bright areas)
            white = (r if r < g else g)
            if b < white:
                white = b
            white_f = white / 255.0
            for _ in range(weight):
                lumas.append(luma)
                whites.append(white_f)

    if not lumas:
        return {"luma": 0.1, "white": 0.0, "score": 0.07, "spread": 0.0}

    lumas.sort()
    whites.sort()
    m = len(lumas)
    med_luma = lumas[m // 2]
    med_white = whites[m // 2]
    p15 = lumas[int(m * 0.15)]
    p85 = lumas[int(m * 0.85)]
    spread = p85 - p15
    # Combined smart brightness + whiteness score
    score = 0.72 * med_luma + 0.28 * med_white
    return {
        "luma": round(med_luma, 3),
        "white": round(med_white, 3),
        "score": round(score, 3),
        "spread": round(spread, 3),
    }


def main():
    x = int(float(sys.argv[1])) if len(sys.argv) > 1 else 0
    y = int(float(sys.argv[2])) if len(sys.argv) > 2 else 0
    w = max(60, int(float(sys.argv[3]))) if len(sys.argv) > 3 else 1600
    h = max(8, int(float(sys.argv[4]))) if len(sys.argv) > 4 else 28

    geom = f"{x},{y} {w}x{h}"
    try:
        proc = subprocess.run(
            ["grim", "-s", "0.25", "-g", geom, "-t", "ppm", "-"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            timeout=1.5,
            check=True,
        )
    except Exception:
        print(json.dumps({
            "ok": False,
            "left": {"luma": 0.1, "white": 0.0, "score": 0.07, "spread": 0.0},
            "center": {"luma": 0.1, "white": 0.0, "score": 0.07, "spread": 0.0},
            "right": {"luma": 0.1, "white": 0.0, "score": 0.07, "spread": 0.0},
        }))
        return

    pw, ph, rgb = parse_ppm(proc.stdout)
    if pw < 3 or ph < 1 or len(rgb) < pw * ph * 3:
        print(json.dumps({"ok": False}))
        return

    c1 = pw // 3
    c2 = (pw * 2) // 3
    out = {
        "ok": True,
        "left": analyze_zone(rgb, pw, ph, 0, c1),
        "center": analyze_zone(rgb, pw, ph, c1, c2),
        "right": analyze_zone(rgb, pw, ph, c2, pw),
    }
    print(json.dumps(out))


if __name__ == "__main__":
    main()
