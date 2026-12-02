#!/usr/bin/env python3
"""Read & update dsearch configuration (~/.config/dsearch/config.toml) for Quickshell Launcher."""

import json
import os
import re
import subprocess
import sys


CONFIG_PATH = os.path.expanduser("~/.config/dsearch/config.toml")


def read_effective() -> dict:
    try:
        out = subprocess.check_output(["dsearch", "config", "show"], text=True, stderr=subprocess.DEVNULL)
        data = json.loads(out)
        s = data.get("settings", {})
        search = s.get("search", {})
        indexing = s.get("indexing", {})
        images = indexing.get("images", {})
        pdf = indexing.get("pdf", {})
        res = s.get("resources", {})
        return {
            "include_hidden": bool(search.get("include_hidden", False)),
            "default_limit": int(search.get("default_limit", 20)),
            "scan_max_depth": int(search.get("scan_max_depth", 6)),
            "excluded_extensions": [str(x).lower().lstrip(".") for x in (search.get("excluded_extensions") or [])],
            "embeddings_enabled": bool(indexing.get("embeddings_enabled", False)),
            "images_ocr": bool(images.get("ocr", True)),
            "images_captions": bool(images.get("captions", False)),
            "pdf_enabled": bool(pdf.get("enabled", True)),
            "pause_on_battery": bool(res.get("pause_on_battery", True)),
        }
    except Exception as e:
        return {"error": str(e)}


def _scan_toml_value_end(body: str, start: int) -> int:
    """Return index immediately after a TOML value starting at `start`, respecting quotes & brackets."""
    n = len(body)
    i = start
    while i < n and body[i] in " \t":
        i += 1
    if i >= n:
        return i

    ch = body[i]
    # Multi-line basic or literal strings
    if body[i : i + 3] in ('"""', "'''"):
        delim = body[i : i + 3]
        i += 3
        while i < n:
            if delim == '"""' and body[i] == "\\":
                i += 2
                continue
            if body[i : i + 3] == delim:
                return i + 3
            i += 1
        return n

    # Single-line basic or literal strings
    if ch in ('"', "'"):
        i += 1
        while i < n and body[i] != "\n":
            if ch == '"' and body[i] == "\\":
                i += 2
                continue
            if body[i] == ch:
                return i + 1
            i += 1
        return i

    # Array (potentially multi-line, may contain quoted strings or comments)
    if ch == "[":
        depth = 0
        in_quote = ""
        while i < n:
            c = body[i]
            if in_quote:
                if in_quote == '"' and c == "\\":
                    i += 2
                    continue
                if c == in_quote:
                    in_quote = ""
                i += 1
                continue
            if c in ('"', "'"):
                in_quote = c
            elif c == "#":
                nl = body.find("\n", i)
                i = n if nl == -1 else nl
                continue
            elif c == "[":
                depth += 1
            elif c == "]":
                depth -= 1
                if depth == 0:
                    return i + 1
            i += 1
        return n

    # Bare scalar value (bool, number, date): stop before inline comment or newline
    while i < n and body[i] not in "\r\n#":
        i += 1
    while i > start and body[i - 1] in " \t":
        i -= 1
    return i


def update_toml_key(section: str, key: str, raw_toml_value: str) -> None:
    if not os.path.exists(CONFIG_PATH):
        subprocess.run(["dsearch", "config", "init"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with open(CONFIG_PATH, "r", encoding="utf-8") as f:
        text = f.read()

    # Locate section [section]
    sec_pat = re.compile(r"(?m)^\[%s\]\s*$" % re.escape(section))
    m = sec_pat.search(text)
    if not m:
        if text and not text.endswith("\n"):
            text += "\n"
        text += f"\n[{section}]\n{key} = {raw_toml_value}\n"
    else:
        sec_start = m.end()
        next_sec = re.search(r"(?m)^\[.+\]\s*$", text[sec_start:])
        sec_end = sec_start + next_sec.start() if next_sec else len(text)
        body = text[sec_start:sec_end]

        key_pat = re.compile(r"(?m)^[ \t]*%s[ \t]*=[ \t]*" % re.escape(key))
        km = key_pat.search(body)
        if km:
            val_end = _scan_toml_value_end(body, km.end())
            new_body = body[: km.start()] + f"{key} = {raw_toml_value}" + body[val_end:]
        else:
            prefix = "" if (body.endswith("\n") or not body) else "\n"
            new_body = body + prefix + f"{key} = {raw_toml_value}\n"
        text = text[:sec_start] + new_body + text[sec_end:]

    tmp = CONFIG_PATH + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, CONFIG_PATH)


def main() -> int:
    if len(sys.argv) < 2:
        print(json.dumps(read_effective()))
        return 0

    cmd = sys.argv[1]
    if cmd == "get":
        print(json.dumps(read_effective()))
        return 0

    if cmd == "set" and len(sys.argv) >= 4:
        dotted = sys.argv[2]
        val = sys.argv[3]

        if dotted == "search.excluded_extensions":
            try:
                exts = json.loads(val)
                if not isinstance(exts, list):
                    exts = []
            except Exception:
                exts = [x.strip().lower().lstrip(".") for x in val.split(",") if x.strip()]
            clean = []
            for e in exts:
                c = str(e).strip().lower().lstrip(".")
                if c and c not in clean:
                    clean.append(c)
            if clean:
                arr = "[\n" + "".join(f"    {json.dumps(e)},\n" for e in clean) + "]"
            else:
                arr = "[]"
            update_toml_key("search", "excluded_extensions", arr)
            print(json.dumps(read_effective()))
            return 0

        # Try native dsearch config set first; fallback to direct TOML edit
        r = subprocess.run(
            ["dsearch", "config", "set", dotted, val],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        if r.returncode != 0:
            parts = dotted.rsplit(".", 1)
            if len(parts) == 2:
                sec, key = parts
                low = val.lower()
                if low in ("true", "false"):
                    toml_v = low
                elif val.lstrip("-").isdigit():
                    toml_v = val
                else:
                    toml_v = json.dumps(val)
                update_toml_key(sec, key, toml_v)

        print(json.dumps(read_effective()))
        return 0

    return 1


if __name__ == "__main__":
    sys.exit(main())
