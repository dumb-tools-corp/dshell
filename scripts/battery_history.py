#!/usr/bin/env python3
"""Collect battery hardware details, 24h UPower history, and screen-on stats as JSON."""

import glob
import json
import os
import re
import subprocess
import time
from datetime import datetime


def read_text(path, default=""):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return f.read().strip()
    except OSError:
        return default


def read_int(path, default=0):
    val = read_text(path, "")
    try:
        return int(val)
    except ValueError:
        return default


def find_battery_sysfs():
    bats = sorted(glob.glob("/sys/class/power_supply/BAT*"))
    return bats[0] if bats else ""


def find_limit_backend():
    acer = "/sys/bus/wmi/drivers/acer-wmi-battery/health_mode"
    if os.path.exists(acer):
        val = read_text(acer, "0")
        return {
            "supported": True,
            "kind": "acer",
            "path": acer,
            "enabled": val == "1",
            "limit": 80,
            "writable": os.access(acer, os.W_OK),
        }
    bat = find_battery_sysfs()
    if bat:
        thresh = os.path.join(bat, "charge_control_end_threshold")
        if os.path.exists(thresh):
            v = read_int(thresh, 100)
            return {
                "supported": True,
                "kind": "threshold",
                "path": thresh,
                "enabled": 0 < v <= 85,
                "limit": v if 0 < v <= 100 else 80,
                "writable": os.access(thresh, os.W_OK),
            }
    return {
        "supported": False,
        "kind": "none",
        "path": "",
        "enabled": False,
        "limit": 80,
        "writable": False,
    }


def read_sysfs_stats():
    bat = find_battery_sysfs()
    if not bat:
        return {
            "present": False,
            "energyFullWh": 0.0,
            "energyDesignWh": 0.0,
            "healthPercent": 100,
            "cycleCount": 0,
            "powerWatts": 0.0,
            "capacity": 0,
            "status": "Unknown",
        }

    v_design = read_int(os.path.join(bat, "voltage_min_design"), 0)
    v_now = read_int(os.path.join(bat, "voltage_now"), 0) or v_design

    e_full = read_int(os.path.join(bat, "energy_full"), 0)
    e_design = read_int(os.path.join(bat, "energy_full_design"), 0)
    if e_full > 0:
        full_wh = e_full / 1e6
        design_wh = (e_design / 1e6) if e_design > 0 else full_wh
    else:
        c_full = read_int(os.path.join(bat, "charge_full"), 0)
        c_design = read_int(os.path.join(bat, "charge_full_design"), 0)
        v_ref = v_design or v_now or 11400000
        full_wh = (c_full * v_ref) / 1e12 if c_full > 0 else 0.0
        design_wh = (c_design * v_ref) / 1e12 if c_design > 0 else full_wh

    health = 100
    if design_wh > 0.1 and full_wh > 0.1:
        health = max(1, min(100, round((full_wh / design_wh) * 100)))

    p_now = read_int(os.path.join(bat, "power_now"), 0)
    if p_now > 0:
        watts = p_now / 1e6
    else:
        cur_now = abs(read_int(os.path.join(bat, "current_now"), 0))
        watts = (cur_now * (v_now or v_design)) / 1e12 if cur_now > 0 else 0.0

    return {
        "present": True,
        "energyFullWh": round(full_wh, 1),
        "energyDesignWh": round(design_wh, 1),
        "healthPercent": int(health),
        "cycleCount": read_int(os.path.join(bat, "cycle_count"), 0),
        "powerWatts": round(watts, 1),
        "capacity": read_int(os.path.join(bat, "capacity"), 0),
        "status": read_text(os.path.join(bat, "status"), "Unknown"),
    }


def find_upower_battery_path():
    try:
        out = subprocess.check_output(["upower", "-e"], text=True, stderr=subprocess.DEVNULL, timeout=3)
        for line in out.splitlines():
            line = line.strip()
            if "battery_" in line:
                return line
    except Exception:
        pass
    return "/org/freedesktop/UPower/devices/battery_BAT1"


def fetch_upower_history(obj_path):
    """Returns list of (timestamp, pct, state) sorted ascending by timestamp."""
    try:
        out = subprocess.check_output(
            [
                "gdbus", "call", "--system",
                "--dest", "org.freedesktop.UPower",
                "--object-path", obj_path,
                "--method", "org.freedesktop.UPower.Device.GetHistory",
                "charge", "90000", "2000",
            ],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=3,
        )
    except Exception:
        return []

    pts = []
    for ts_s, val_s, st_s in re.findall(r"\((?:uint32 )?(\d+),\s*([0-9.]+),\s*(?:uint32 )?(\d+)\)", out):
        pts.append((int(ts_s), float(val_s), int(st_s)))
    pts.sort(key=lambda x: x[0])
    return pts


def fetch_sleep_intervals(window_start, now_ts):
    """Parse paired systemd-suspend intervals per boot from journalctl over the last 24h."""
    intervals = []
    try:
        out = subprocess.check_output(
            [
                "journalctl",
                "--since", f"@{int(window_start - 7200)}",
                "-u", "systemd-suspend.service",
                "-o", "short-unix",
                "--no-pager",
            ],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=3,
        )
    except Exception:
        return intervals

    sleep_start = None
    for line in out.splitlines():
        if line.startswith("-- Boot "):
            sleep_start = None
            continue
        m = re.match(r"^(\d+(?:\.\d+)?)\s+", line)
        if not m:
            continue
        ts = float(m.group(1))
        if ts > now_ts + 60:
            continue
        if "Performing sleep operation" in line or "Starting System Suspend" in line:
            if sleep_start is None:
                sleep_start = ts
        elif "System returned from sleep" in line or "Finished System Suspend" in line:
            if sleep_start is not None and ts > sleep_start:
                a = max(window_start, sleep_start)
                b = min(now_ts, ts)
                if b > a:
                    intervals.append((a, b))
            sleep_start = None

    return intervals


def fetch_boot_spans(window_start, now_ts):
    """Return powered-on boot spans [(start, end), ...] clipped to [window_start, now_ts]."""
    try:
        out = subprocess.check_output(
            ["journalctl", "--list-boots", "-o", "json"],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=3,
        )
        boots = json.loads(out)
    except Exception:
        return []

    spans = []
    for b in boots:
        first_us = b.get("first_entry", 0)
        last_us = b.get("last_entry", 0)
        if not first_us or not last_us:
            continue
        s = first_us / 1e6
        e = last_us / 1e6
        if b.get("index") == 0:
            e = max(e, float(now_ts))
        if e < window_start or s > now_ts + 60:
            continue
        a = max(window_start, s)
        z = min(now_ts, e)
        if z > a:
            spans.append((a, z))
    spans.sort()
    return spans


def merge_intervals(spans):
    spans = sorted((a, b) for a, b in spans if b > a)
    merged = []
    for a, b in spans:
        if merged and a <= merged[-1][1]:
            merged[-1] = (merged[-1][0], max(merged[-1][1], b))
        else:
            merged.append((a, b))
    return merged


def subtract_intervals(base_spans, sub_spans):
    result = list(base_spans)
    for sa, sb in sub_spans:
        nxt = []
        for a, b in result:
            if sb <= a or sa >= b:
                nxt.append((a, b))
            else:
                if a < sa:
                    nxt.append((a, sa))
                if sb < b:
                    nxt.append((sb, b))
        result = nxt
    return result


def build_24h_summary(pts, current_pct, current_status):
    now_ts = int(time.time())
    cur_hour_start = now_ts - (now_ts % 3600)
    first_hour_start = cur_hour_start - 23 * 3600
    window_start = now_ts - 86400

    # Keep valid UPower points within [first_hour_start - 7200, now_ts]
    valid_pts = [
        (ts, pct, st)
        for ts, pct, st in pts
        if not (pct == 0.0 and st == 0) and ts <= now_ts + 60
    ]

    # Compute Used (24h): track discharging segments only (state 2 = discharging)
    # Ignore oscillating sensor noise by enforcing a plausible discharge rate (<= 3%/min + 2%)
    used_pct = 0.0
    prev_ts = None
    prev_pct = None
    prev_st = None
    for ts, pct, st in valid_pts:
        if ts < window_start:
            prev_ts, prev_pct, prev_st = ts, pct, st
            continue
        if prev_pct is not None and st == 2 and prev_st == 2 and pct < prev_pct:
            dt_min = max(0.5, (ts - prev_ts) / 60.0)
            drop = prev_pct - pct
            if drop <= max(4.0, dt_min * 3.0):
                used_pct += drop
        prev_ts, prev_pct, prev_st = ts, pct, st

    if (
        prev_pct is not None
        and current_status == "Discharging"
        and prev_st == 2
        and current_pct < prev_pct
    ):
        drop = prev_pct - current_pct
        if drop <= 15.0:
            used_pct += drop

    # Compute awake (screen-on) spans from boots minus suspend intervals
    boot_spans = merge_intervals(fetch_boot_spans(window_start, now_ts))
    sleep_spans = merge_intervals(fetch_sleep_intervals(window_start, now_ts))

    if boot_spans:
        awake_spans = subtract_intervals(boot_spans, sleep_spans)
    else:
        # Fallback if journalctl boot list unavailable: invert sleep spans + long UPower gaps
        inactive = list(sleep_spans)
        for i in range(len(valid_pts) - 1):
            t0, _, _ = valid_pts[i]
            t1, _, _ = valid_pts[i + 1]
            if t1 - t0 >= 2700:
                inactive.append((max(window_start, t0), min(now_ts, t1)))
        awake_spans = subtract_intervals([(window_start, now_ts)], merge_intervals(inactive))

    screen_on_secs = max(0, min(86400, int(round(sum(b - a for a, b in awake_spans)))))

    def awake_overlap(s, e):
        ov = 0.0
        for a, b in awake_spans:
            lo = max(s, a)
            hi = min(e, b)
            if hi > lo:
                ov += (hi - lo)
        return ov

    # Build 24 hourly bars
    bars = []
    last_known_pct = None
    last_known_state = 0
    for ts, pct, st in valid_pts:
        if ts < first_hour_start:
            last_known_pct = pct
            last_known_state = st
        else:
            break

    for idx in range(24):
        b_start = first_hour_start + idx * 3600
        b_end = min(now_ts, b_start + 3600)
        span = max(1, b_end - b_start)

        in_bucket = [(ts, pct, st) for ts, pct, st in valid_pts if b_start <= ts < b_start + 3600]
        if in_bucket:
            # Use median to suppress single-sample spikes
            sorted_p = sorted(p for _, p, _ in in_bucket)
            level = sorted_p[len(sorted_p) // 2]
            charging = any(st == 1 for _, _, st in in_bucket)
            plugged = any(st in (1, 4, 5) for _, _, st in in_bucket)
            last_known_pct = in_bucket[-1][1]
            last_known_state = in_bucket[-1][2]
        elif idx == 23:
            level = float(current_pct)
            charging = current_status == "Charging"
            plugged = current_status in ("Charging", "Full", "Not charging")
        else:
            level = last_known_pct if last_known_pct is not None else 0.0
            charging = last_known_state == 1
            plugged = last_known_state in (1, 4, 5)

        if idx == 23 and current_status == "Charging":
            charging = True

        aw = awake_overlap(b_start, b_end)
        active = (aw / span) >= 0.25 if idx < 23 else True

        hour_label = datetime.fromtimestamp(b_start).strftime("%H:00")
        bars.append({
            "hour": hour_label,
            "level": round(max(0.0, min(100.0, level))),
            "active": bool(active),
            "charging": bool(charging),
            "plugged": bool(plugged),
            "hasData": bool(in_bucket or last_known_pct is not None or idx == 23),
        })

    return {
        "bars": bars,
        "screenOnSeconds": screen_on_secs,
        "usedPercent": round(used_pct),
    }


def main():
    sysfs = read_sysfs_stats()
    limit = find_limit_backend()
    obj_path = find_upower_battery_path()
    pts = fetch_upower_history(obj_path)
    summary = build_24h_summary(pts, sysfs["capacity"], sysfs["status"])

    payload = {
        "sysfs": sysfs,
        "limit": limit,
        "history": summary["bars"],
        "screenOnSeconds": summary["screenOnSeconds"],
        "usedPercent": summary["usedPercent"],
    }
    print(json.dumps(payload, separators=(",", ":")))


if __name__ == "__main__":
    main()
