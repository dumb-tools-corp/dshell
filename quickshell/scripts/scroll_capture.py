#!/usr/bin/env python3
"""Live vertical scrolling screenshot capture & stitcher for Quickshell CaptureStudio.

Captures frames of a Wayland region via `grim -g ... -t ppm -`, detects vertical
scroll offsets with sticky header/footer resilience using normalized correlation
in numpy, stitches cleanly with feathered seams, writes a live preview thumbnail,
and communicates via line-delimited JSON on stdout and commands on stdin:
  stdin commands: SNAP | DONE | CANCEL
"""

import argparse
import io
import json
import os
import select
import signal
import subprocess
import sys
import time
from typing import Optional, Tuple

import numpy as np
from PIL import Image


MAX_CANVAS_HEIGHT = 32000


def emit(obj: dict) -> None:
    sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def grab_frame(geometry: str) -> Optional[np.ndarray]:
    """Capture region via grim as uncompressed PPM -> RGB numpy array (H, W, 3)."""
    try:
        res = subprocess.run(
            ["grim", "-g", geometry, "-t", "ppm", "-"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            timeout=2.5,
            check=False,
        )
        if res.returncode != 0 or not res.stdout:
            return None
        img = Image.open(io.BytesIO(res.stdout)).convert("RGB")
        return np.asarray(img, dtype=np.uint8)
    except Exception:
        return None


def to_luma_half(rgb: np.ndarray) -> np.ndarray:
    """Fast 2x downsampled luminance array for rapid overlap matching."""
    sub = rgb[::2, ::2]
    return (
        0.299 * sub[:, :, 0].astype(np.float32)
        + 0.587 * sub[:, :, 1].astype(np.float32)
        + 0.114 * sub[:, :, 2].astype(np.float32)
    )


def detect_static_margins(prev_g: np.ndarray, curr_g: np.ndarray) -> Tuple[int, int]:
    """Detect sticky top header and bottom footer rows (in half-res coordinates)."""
    h, w = prev_g.shape
    # Ignore outermost 10% left/right (scrollbars / window borders)
    x0 = max(1, int(w * 0.08))
    x1 = max(x0 + 4, int(w * 0.90))
    row_diff = np.mean(np.abs(prev_g[:, x0:x1] - curr_g[:, x0:x1]), axis=1)

    max_top = int(h * 0.30)
    top_static = 0
    while top_static < max_top and row_diff[top_static] < 1.2:
        top_static += 1

    max_bot = int(h * 0.25)
    bot_static = 0
    while bot_static < max_bot and row_diff[h - 1 - bot_static] < 1.2:
        bot_static += 1

    # Add a small safety padding if a sticky bar was detected
    if top_static > 6:
        top_static = min(max_top, top_static + 3)
    else:
        top_static = 0
    if bot_static > 6:
        bot_static = min(max_bot, bot_static + 3)
    else:
        bot_static = 0

    return top_static, bot_static


def find_vertical_shift(
    prev_rgb: np.ndarray, curr_rgb: np.ndarray
) -> Tuple[Optional[int], int, int]:
    """Estimate downward scroll shift dy (in full-res pixels) between prev and curr.

    Returns (dy, sticky_top_px, sticky_bot_px). dy is None if no reliable downward overlap.
    """
    h, w, _ = prev_rgb.shape
    if h < 40 or w < 40:
        return None, 0, 0

    prev_g = to_luma_half(prev_rgb)
    curr_g = to_luma_half(curr_rgb)
    hh, hw = prev_g.shape

    x0 = max(1, int(hw * 0.08))
    x1 = max(x0 + 8, int(hw * 0.90))

    # Quick unchanged-frame check
    overall_diff = float(np.mean(np.abs(prev_g[:, x0:x1] - curr_g[:, x0:x1])))
    if overall_diff < 1.3:
        return 0, 0, 0

    top_s, bot_s = detect_static_margins(prev_g, curr_g)
    body_h = hh - top_s - bot_s
    if body_h < 24:
        top_s, bot_s = 0, 0
        body_h = hh

    p_body = prev_g[top_s : hh - bot_s, x0:x1]
    c_body = curr_g[top_s : hh - bot_s, x0:x1]

    # Search across multiple distinctive template bands (preferring lower bands so large
    # downward scrolls stay inside curr's viewport) and pick the highest-confidence verified shift.
    band_h = max(14, min(36, body_h // 5))
    candidates = []
    for frac in (0.78, 0.66, 0.54, 0.42):
        by = int(body_h * frac)
        if by + band_h > body_h:
            by = body_h - band_h
        if by < 4:
            continue
        patch = p_body[by : by + band_h, :]
        var = float(np.std(patch)) + 0.5 * float(np.mean(np.abs(np.diff(patch, axis=0))))
        if var >= 1.5:
            candidates.append((by, var))

    if not candidates:
        return None, top_s * 2, bot_s * 2

    best_verified_dy_half = None
    best_verified_mad = 999.0

    for band_y, _var in candidates:
        tpl = p_body[band_y : band_y + band_h, :]
        tpl_zm = tpl - float(np.mean(tpl))
        tpl_norm = float(np.linalg.norm(tpl_zm))
        if tpl_norm < 1e-3:
            continue

        # Content at `band_y` in prev moves UP to `y_c = band_y - dy_half` in curr.
        max_y = band_y - 3  # at least 6 full-res pixels of downward movement
        if max_y < 0:
            continue

        best_score = -1.0
        best_mad = 999.0
        best_dy_half = None

        for y_c in range(0, max_y + 1):
            cand = c_body[y_c : y_c + band_h, :]
            mad = float(np.mean(np.abs(cand - tpl)))
            if mad > 24.0:
                continue
            cand_zm = cand - float(np.mean(cand))
            denom = tpl_norm * float(np.linalg.norm(cand_zm))
            ncc = float(np.sum(tpl_zm * cand_zm) / denom) if denom > 1e-3 else 0.0
            score = ncc - (mad / 120.0)
            if score > best_score:
                best_score = score
                best_mad = mad
                best_dy_half = band_y - y_c

        if best_dy_half is None or best_score < 0.78 or best_mad > 15.0:
            continue

        ov_h = body_h - best_dy_half
        if ov_h < 12:
            continue
        full_mad = float(np.mean(np.abs(p_body[best_dy_half:body_h, :] - c_body[0:ov_h, :])))
        if full_mad <= 14.5 and full_mad < best_verified_mad:
            best_verified_mad = full_mad
            best_verified_dy_half = best_dy_half
            if full_mad < 2.5:
                break  # exact pixel-level lock found

    if best_verified_dy_half is None:
        return None, top_s * 2, bot_s * 2

    best_dy_half = best_verified_dy_half

    # Refine shift to 1px accuracy in full-res space around best_dy_half * 2
    top_px = top_s * 2
    bot_px = bot_s * 2
    fx0 = max(2, int(w * 0.08))
    fx1 = max(fx0 + 16, int(w * 0.90))
    body_px = h - top_px - bot_px
    base_dy = best_dy_half * 2

    best_full_dy = base_dy
    best_full_err = 9999.0
    p_full = prev_rgb[top_px : h - bot_px, fx0:fx1, :].astype(np.int16)
    c_full = curr_rgb[top_px : h - bot_px, fx0:fx1, :].astype(np.int16)

    for dy in range(max(4, base_dy - 3), min(body_px - 12, base_dy + 4)):
        ov = body_px - dy
        # Sample up to 80 evenly spaced rows in overlap for fast exact refinement
        step = max(1, ov // 80)
        err = float(np.mean(np.abs(p_full[dy:body_px:step] - c_full[0:ov:step])))
        if err < best_full_err:
            best_full_err = err
            best_full_dy = dy

    if best_full_err > 15.0:
        return None, top_px, bot_px

    return best_full_dy, top_px, bot_px


def trim_tail_rows(chunks: list[np.ndarray], n_rows: int) -> np.ndarray:
    """Remove and return the bottom `n_rows` rows from `chunks` in O(tail) time."""
    if n_rows <= 0 or not chunks:
        return np.empty((0, 0, 3), dtype=np.uint8)
    taken: list[np.ndarray] = []
    rem = n_rows
    while rem > 0 and chunks:
        last = chunks[-1]
        lh = last.shape[0]
        if lh <= rem:
            taken.append(chunks.pop())
            rem -= lh
        else:
            chunks[-1] = last[:-rem]
            taken.append(last[-rem:])
            rem = 0
    taken.reverse()
    return taken[0] if len(taken) == 1 else np.concatenate(taken, axis=0)


def peek_tail_rows(chunks: list[np.ndarray], n_rows: int) -> np.ndarray:
    """Return the bottom `n_rows` rows from `chunks` without modifying `chunks`."""
    if n_rows <= 0 or not chunks:
        return np.empty((0, 0, 3), dtype=np.uint8)
    taken: list[np.ndarray] = []
    rem = n_rows
    for chunk in reversed(chunks):
        lh = chunk.shape[0]
        if lh <= rem:
            taken.append(chunk)
            rem -= lh
        else:
            taken.append(chunk[-rem:])
            rem = 0
        if rem == 0:
            break
    taken.reverse()
    return taken[0] if len(taken) == 1 else np.concatenate(taken, axis=0)


def write_preview(chunks: list[np.ndarray], total_height: int, width: int, preview_path: str) -> None:
    """Write a compact preview PNG atomically for the Quickshell floating HUD.

    Crops only the bottom strip BEFORE resizing so cost stays O(1) even on tall captures.
    """
    if not preview_path or not chunks or total_height <= 0 or width <= 0:
        return
    try:
        max_w = 240
        max_h = 480
        ratio = min(1.0, max_w / float(width))
        src_rows = min(total_height, int(np.ceil(max_h / max(1e-6, ratio))) + 2)
        strip = peek_tail_rows(chunks, src_rows)
        img = Image.fromarray(strip)
        if img.width > max_w:
            nh = max(1, int(round(img.height * ratio)))
            img = img.resize((max_w, nh), Image.Resampling.BILINEAR)
        if img.height > max_h:
            img = img.crop((0, img.height - max_h, img.width, img.height))
        tmp = preview_path + ".tmp.png"
        img.save(tmp, format="PNG", compress_level=1)
        os.replace(tmp, preview_path)
    except Exception:
        pass


def copy_to_clipboard(png_path: str) -> None:
    try:
        with open(png_path, "rb") as f:
            data = f.read()
        subprocess.run(
            ["wl-copy", "--type", "image/png"],
            input=data,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=3,
            check=False,
        )
    except Exception:
        pass


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--geometry", required=True, help="grim geometry string: 'X,Y WxH'")
    ap.add_argument("--out", required=True, help="Final output PNG path")
    ap.add_argument("--preview", default="", help="Live preview PNG path")
    ap.add_argument("--interval", type=float, default=0.16, help="Capture poll interval in seconds")
    args = ap.parse_args()

    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)

    stop_requested = False
    cancel_requested = False

    def handle_sig(_signum, _frame):
        nonlocal stop_requested
        stop_requested = True

    signal.signal(signal.SIGTERM, handle_sig)
    signal.signal(signal.SIGINT, handle_sig)

    first = grab_frame(args.geometry)
    if first is None:
        emit({"type": "error", "message": "Failed to capture initial frame"})
        return 1

    # Maintain:
    # - body_chunks: list of RGB arrays (O(N) concatenation once at save instead of O(N^2) per frame).
    sticky_bot_px = 0
    body_chunks: list[np.ndarray] = [first.copy()]
    canvas_width = int(first.shape[1])
    total_height = int(first.shape[0])
    last_frame = first
    frames = 1
    no_overlap_streak = 0

    write_preview(body_chunks, total_height, canvas_width, args.preview)
    emit(
        {
            "type": "progress",
            "frames": frames,
            "width": canvas_width,
            "height": total_height,
            "delta": 0,
            "status": "ready",
            "preview": args.preview,
        }
    )

    last_capture = time.monotonic()

    while not stop_requested and not cancel_requested:
        # Poll stdin non-blocking for DONE / CANCEL / SNAP
        rlist, _, _ = select.select([sys.stdin], [], [], 0.04)
        force_snap = False
        if rlist:
            line = sys.stdin.readline()
            if not line:
                stop_requested = True
                break
            cmd = line.strip().upper()
            if cmd == "DONE":
                stop_requested = True
                break
            elif cmd == "CANCEL":
                cancel_requested = True
                break
            elif cmd == "SNAP":
                force_snap = True

        now = time.monotonic()
        if not force_snap and (now - last_capture) < args.interval:
            continue
        last_capture = now

        curr = grab_frame(args.geometry)
        if curr is None or curr.shape != last_frame.shape:
            continue

        dy, top_px, bot_px = find_vertical_shift(last_frame, curr)

        if dy == 0:
            # No movement
            continue
        elif dy is None:
            no_overlap_streak += 1
            if no_overlap_streak >= 2:
                emit(
                    {
                        "type": "status",
                        "status": "too_fast",
                        "message": "Scroll slightly slower for overlap",
                        "frames": frames,
                        "width": canvas_width,
                        "height": total_height,
                    }
                )
            continue

        # Valid downward scroll of `dy` pixels!
        no_overlap_streak = 0
        h = curr.shape[0]
        if bot_px > sticky_bot_px:
            sticky_bot_px = bot_px

        # Compute resulting height before mutating body_chunks
        strip_footer = sticky_bot_px > 0 and total_height > sticky_bot_px + dy
        base_height = (total_height - sticky_bot_px) if strip_footer else total_height
        new_slice = curr[h - sticky_bot_px - dy : h] if strip_footer else curr[h - dy : h]

        if base_height + new_slice.shape[0] > MAX_CANVAS_HEIGHT:
            emit(
                {
                    "type": "status",
                    "status": "limit",
                    "message": "Max height reached",
                    "frames": frames,
                    "width": canvas_width,
                    "height": total_height,
                }
            )
            stop_requested = True
            break

        # Strip previous sticky footer from tail before appending newly revealed rows
        if strip_footer:
            trim_tail_rows(body_chunks, sticky_bot_px)
            total_height -= sticky_bot_px

        # Subtle 4px seam feathering for ultra-clean transitions
        seam = min(4, total_height, int(new_slice.shape[0]))
        if seam >= 2 and sticky_bot_px == 0:
            overlap_ref = curr[h - dy - seam : h - dy]
            tail = trim_tail_rows(body_chunks, seam)
            if overlap_ref.shape == tail.shape:
                alpha = np.linspace(0.2, 0.8, seam, dtype=np.float32)[:, None, None]
                blended = (
                    tail.astype(np.float32) * (1.0 - alpha)
                    + overlap_ref.astype(np.float32) * alpha
                ).astype(np.uint8)
                body_chunks.append(blended)
            else:
                body_chunks.append(tail)

        body_chunks.append(new_slice.copy())
        total_height += int(new_slice.shape[0])
        last_frame = curr
        frames += 1

        write_preview(body_chunks, total_height, canvas_width, args.preview)
        emit(
            {
                "type": "progress",
                "frames": frames,
                "width": canvas_width,
                "height": total_height,
                "delta": int(dy),
                "status": "ok",
                "preview": args.preview,
            }
        )

    if cancel_requested:
        emit({"type": "cancelled"})
        return 0

    try:
        canvas_body = body_chunks[0] if len(body_chunks) == 1 else np.concatenate(body_chunks, axis=0)
        out_img = Image.fromarray(canvas_body)
        out_img.save(args.out, format="PNG")
        copy_to_clipboard(args.out)
        emit(
            {
                "type": "done",
                "path": args.out,
                "width": int(canvas_body.shape[1]),
                "height": int(canvas_body.shape[0]),
                "frames": frames,
            }
        )
        return 0
    except Exception as exc:
        emit({"type": "error", "message": str(exc)})
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
