#!/usr/bin/env python3
"""Extract valid folder and file paths from Wayland clipboard or passed URI/path arguments.

Supports Nautilus/GTK (x-special/gnome-copied-files), standard file managers
(text/uri-list), and plain-text paths. Never moves or modifies files on disk.
"""
import json
import os
import subprocess
import sys
import urllib.parse


def parse_candidates(raw: str) -> list[dict]:
    out: list[dict] = []
    seen: set[str] = set()
    for line in (raw or "").splitlines():
        s = line.strip().strip('"').strip("'")
        if not s or s.startswith("#") or s in ("copy", "cut"):
            continue
        if s.startswith("file://"):
            s = urllib.parse.unquote(urllib.parse.urlparse(s).path)
        elif not (s.startswith("/") or s.startswith("~/") or s == "~"):
            # Avoid matching arbitrary relative words from plain-text clipboard content
            continue
        s = os.path.expanduser(s)
        if s and os.path.exists(s):
            norm = os.path.normpath(s)
            if norm not in seen:
                seen.add(norm)
                out.append({"path": norm, "isFile": not os.path.isdir(norm)})
    return out


def read_clipboard() -> list[dict]:
    for mime in ("x-special/gnome-copied-files", "text/uri-list", "text/plain;charset=utf-8", "text/plain"):
        try:
            res = subprocess.run(
                ["wl-paste", "--no-newline", "--type", mime],
                capture_output=True,
                text=True,
                timeout=1.5,
                check=False,
            )
            if res.returncode == 0 and res.stdout.strip():
                items = parse_candidates(res.stdout)
                if items:
                    return items
        except Exception:
            continue
    return []


def main() -> int:
    if len(sys.argv) > 1 and sys.argv[1] == "--parse":
        raw = "\n".join(sys.argv[2:])
        items = parse_candidates(raw)
    else:
        items = read_clipboard()
    print(json.dumps({"paths": [it["path"] for it in items], "items": items}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
