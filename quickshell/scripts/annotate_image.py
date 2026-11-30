#!/usr/bin/env python3
"""Image crop & annotation compositor for Quickshell CaptureStudio.

Modes:
  crop     --src <png> --out <png> --x X --y Y --w W --h H [--copy]
  annotate --src <png> --out <png> --ops-json <json_file> [--copy]
"""

import argparse
import json
import math
import os
import subprocess
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont


def copy_to_clipboard(path: str) -> None:
    try:
        with open(path, "rb") as f:
            data = f.read()
        subprocess.run(
            ["wl-copy", "-t", "image/png"],
            input=data,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=3,
            check=False,
        )
    except Exception:
        pass


def parse_color(hex_str: str, alpha: int = 255):
    s = str(hex_str or "#ef4444").strip().lstrip("#")
    if len(s) == 6:
        r, g, b = int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)
        return (r, g, b, alpha)
    if len(s) == 8:
        a, r, g, b = int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), int(s[6:8], 16)
        return (r, g, b, a)
    return (239, 68, 68, alpha)


def load_font(size: int):
    candidates = [
        "/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Bold.ttf",
        "/usr/share/fonts/TTF/JetBrainsMono-Bold.ttf",
        "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/noto/NotoSans-Bold.ttf",
        "/usr/share/fonts/liberation/LiberationSans-Bold.ttf",
    ]
    for p in candidates:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, max(12, size))
            except Exception:
                pass
    return ImageFont.load_default()


def cmd_crop(args) -> int:
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    img = Image.open(args.src)
    iw, ih = img.size
    scale_x = iw / float(args.logical_w) if args.logical_w > 0 else 1.0
    scale_y = ih / float(args.logical_h) if args.logical_h > 0 else 1.0

    x1 = max(0, min(iw - 1, int(round(args.x * scale_x))))
    y1 = max(0, min(ih - 1, int(round(args.y * scale_y))))
    x2 = max(x1 + 1, min(iw, int(round((args.x + args.w) * scale_x))))
    y2 = max(y1 + 1, min(ih, int(round((args.y + args.h) * scale_y))))

    cropped = img.crop((x1, y1, x2, y2))
    cropped.save(args.out, format="PNG")
    if args.copy:
        copy_to_clipboard(args.out)
    print(json.dumps({"path": args.out, "width": cropped.width, "height": cropped.height}))
    return 0


def cmd_annotate(args) -> int:
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    base = Image.open(args.src).convert("RGBA")
    iw, ih = base.size

    with open(args.ops_json, "r", encoding="utf-8") as f:
        ops = json.load(f)

    overlay = Image.new("RGBA", (iw, ih), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay, "RGBA")

    for op in ops:
        tool = op.get("tool", "")
        stroke = max(1, int(round(float(op.get("width", 4)) * max(1.0, iw / 900.0))))
        col_hex = op.get("color", "#ef4444")

        if tool == "blur":
            x1 = max(0, min(iw, int(round(op["x1"] * iw))))
            y1 = max(0, min(ih, int(round(op["y1"] * ih))))
            x2 = max(0, min(iw, int(round(op["x2"] * iw))))
            y2 = max(0, min(ih, int(round(op["y2"] * ih))))
            lx, rx = min(x1, x2), max(x1, x2)
            ty, by = min(y1, y2), max(y1, y2)
            if rx - lx >= 4 and by - ty >= 4:
                region = base.crop((lx, ty, rx, by))
                # Strong pixelate + blur for true privacy redaction
                pw = max(2, (rx - lx) // 14)
                ph = max(2, (by - ty) // 14)
                redacted = region.resize((pw, ph), Image.Resampling.BILINEAR).resize(
                    (rx - lx, by - ty), Image.Resampling.NEAREST
                )
                redacted = redacted.filter(ImageFilter.GaussianBlur(radius=3))
                base.paste(redacted, (lx, ty))

        elif tool == "rect":
            x1, y1 = op["x1"] * iw, op["y1"] * ih
            x2, y2 = op["x2"] * iw, op["y2"] * ih
            lx, rx = min(x1, x2), max(x1, x2)
            ty, by = min(y1, y2), max(y1, y2)
            col = parse_color(col_hex, 255)
            draw.rectangle([lx, ty, rx, by], outline=col, width=stroke)

        elif tool == "arrow":
            x1, y1 = op["x1"] * iw, op["y1"] * ih
            x2, y2 = op["x2"] * iw, op["y2"] * ih
            col = parse_color(col_hex, 255)
            draw.line([(x1, y1), (x2, y2)], fill=col, width=stroke)
            ang = math.atan2(y2 - y1, x2 - x1)
            head = max(14.0, stroke * 4.2)
            a1 = ang + math.pi * 0.82
            a2 = ang - math.pi * 0.82
            p1 = (x2 + head * math.cos(a1), y2 + head * math.sin(a1))
            p2 = (x2 + head * math.cos(a2), y2 + head * math.sin(a2))
            draw.polygon([(x2, y2), p1, p2], fill=col)

        elif tool in ("pen", "highlight"):
            pts = op.get("points") or []
            if len(pts) >= 2:
                alpha = 105 if tool == "highlight" else 255
                w = stroke * 4 if tool == "highlight" else stroke
                col = parse_color(col_hex, alpha)
                coords = [(p[0] * iw, p[1] * ih) for p in pts]
                draw.line(coords, fill=col, width=w, joint="curve")

        elif tool == "text":
            txt = str(op.get("text", "")).strip()
            if txt:
                x = op["x1"] * iw
                y = op["y1"] * ih
                fsize = max(16, int(round(stroke * 5.2)))
                font = load_font(fsize)
                col = parse_color(col_hex, 255)
                # Subtle dark halo for legibility on any background
                shadow = (0, 0, 0, 190)
                for ox, oy in ((-2, 0), (2, 0), (0, -2), (0, 2)):
                    draw.text((x + ox, y + oy), txt, font=font, fill=shadow)
                draw.text((x, y), txt, font=font, fill=col)

    out = Image.alpha_composite(base, overlay).convert("RGB")
    out.save(args.out, format="PNG")
    if args.copy:
        copy_to_clipboard(args.out)
    print(json.dumps({"path": args.out, "width": out.width, "height": out.height}))
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_crop = sub.add_parser("crop")
    p_crop.add_argument("--src", required=True)
    p_crop.add_argument("--out", required=True)
    p_crop.add_argument("--x", type=float, required=True)
    p_crop.add_argument("--y", type=float, required=True)
    p_crop.add_argument("--w", type=float, required=True)
    p_crop.add_argument("--h", type=float, required=True)
    p_crop.add_argument("--logical-w", type=float, default=0)
    p_crop.add_argument("--logical-h", type=float, default=0)
    p_crop.add_argument("--copy", action="store_true")

    p_ann = sub.add_parser("annotate")
    p_ann.add_argument("--src", required=True)
    p_ann.add_argument("--out", required=True)
    p_ann.add_argument("--ops-json", required=True)
    p_ann.add_argument("--copy", action="store_true")

    args = ap.parse_args()
    if args.cmd == "crop":
        return cmd_crop(args)
    return cmd_annotate(args)


if __name__ == "__main__":
    sys.exit(main())
