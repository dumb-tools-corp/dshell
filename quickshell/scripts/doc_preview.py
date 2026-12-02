#!/usr/bin/env python3
"""Lightweight cached thumbnail and document preview generator for Quickshell.

Supports:
  - list <dir> [--show-hidden] [--limit N] [--thumbs] [--thumb-scale N]
  - file <path> [--page N] [--scale N]
  - thumb <path> [--page N] [--scale N]

Uses only Python stdlib plus optional system pdftoppm / pdfinfo / pdftotext / gs.
All rendered thumbnails are cached in $XDG_RUNTIME_DIR/qs-thumbs.
"""

from __future__ import annotations

import argparse
import hashlib
import html
import json
import mimetypes
import os
import re
import stat
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path
from typing import Any

IMAGE_EXTS = {
    ".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg", ".ico", ".avif", ".tif", ".tiff"
}
PDF_EXTS = {".pdf"}
PS_EXTS = {".ps", ".eps"}
OFFICE_EXTS = {".docx", ".odt", ".pptx", ".odp", ".xlsx", ".ods", ".epub", ".rtf"}
ARCHIVE_EXTS = {".zip", ".tar", ".gz", ".tgz", ".xz", ".bz2", ".zst", ".7z", ".rar"}
VIDEO_EXTS = {".mp4", ".mkv", ".webm", ".mov", ".avi", ".m4v", ".flv", ".wmv"}
AUDIO_EXTS = {".mp3", ".flac", ".ogg", ".opus", ".wav", ".m4a", ".aac"}
TEXT_EXTS = {
    ".txt", ".md", ".markdown", ".rst", ".org", ".tex", ".csv", ".tsv", ".log",
    ".json", ".toml", ".yaml", ".yml", ".xml", ".ini", ".conf", ".cfg", ".env",
    ".py", ".rs", ".js", ".ts", ".jsx", ".tsx", ".qml", ".c", ".h", ".cpp", ".hpp",
    ".go", ".java", ".kt", ".rb", ".php", ".lua", ".sh", ".bash", ".fish", ".zsh",
    ".css", ".scss", ".html", ".htm", ".sql", ".nix", ".vim", ".el", ".zig",
    ".dockerfile", ".makefile", ".gitignore", ".editorconfig",
}


def thumb_cache_dir() -> Path:
    base = os.environ.get("XDG_RUNTIME_DIR") or f"/tmp/qs-thumbs-{os.getuid()}"
    d = Path(base) / "qs-thumbs"
    d.mkdir(parents=True, exist_ok=True)
    return d


def file_cache_key(path: str, st: os.stat_result, page: int, scale: int) -> str:
    raw = f"{path}|{st.st_size}|{st.st_mtime_ns}|p{page}|s{scale}".encode("utf-8", "replace")
    return hashlib.sha256(raw).hexdigest()[:20]


def human_size(size: int) -> str:
    units = ("B", "KB", "MB", "GB", "TB")
    val = float(max(0, size))
    for u in units:
        if val < 1024.0 or u == units[-1]:
            return f"{int(val)} {u}" if u == "B" else f"{val:.1f} {u}"
        val /= 1024.0
    return f"{size} B"


def which(cmd: str) -> str | None:
    for p in os.environ.get("PATH", "").split(os.pathsep):
        cand = os.path.join(p, cmd)
        if os.path.isfile(cand) and os.access(cand, os.X_OK):
            return cand
    return None


MAX_ZIP_ENTRY_BYTES = 16 * 1024 * 1024  # 16 MiB cap against zip-bomb OOM


def safe_zip_read(zf: zipfile.ZipFile, name: str, max_bytes: int = MAX_ZIP_ENTRY_BYTES) -> bytes:
    """Safely read a zip member with an uncompressed size cap."""
    try:
        info = zf.getinfo(name)
        if info.file_size > max_bytes:
            return b""
        with zf.open(info, "r") as fp:
            data = fp.read(max_bytes + 1)
        if len(data) > max_bytes:
            return b""
        return data
    except Exception:
        return b""


def render_pdf_thumb(path: str, st: os.stat_result, page: int = 1, scale: int = 360) -> str:
    pdftoppm = which("pdftoppm")
    if not pdftoppm:
        return ""
    page = max(1, page)
    key = file_cache_key(path, st, page, scale)
    out_base = thumb_cache_dir() / f"pdf-{key}"
    out_png = Path(f"{out_base}.png")
    if out_png.is_file() and out_png.stat().st_size > 0:
        return str(out_png)
    try:
        subprocess.run(
            [pdftoppm, "-singlefile", "-png", "-f", str(page), "-l", str(page),
             "-scale-to", str(scale), "--", path, str(out_base)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=6,
            check=False,
        )
        if out_png.is_file() and out_png.stat().st_size > 0:
            return str(out_png)
    except Exception:
        pass
    return ""


def render_ps_thumb(path: str, st: os.stat_result, scale: int = 360) -> str:
    gs = which("gs")
    if not gs:
        return ""
    key = file_cache_key(path, st, 1, scale)
    out_png = thumb_cache_dir() / f"ps-{key}.png"
    if out_png.is_file() and out_png.stat().st_size > 0:
        return str(out_png)
    try:
        subprocess.run(
            [gs, "-dSAFER", "-dBATCH", "-dNOPAUSE", "-sDEVICE=png16m",
             "-r96", "-dFirstPage=1", "-dLastPage=1", f"-sOutputFile={out_png}", "--", path],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=6,
            check=False,
        )
        if out_png.is_file() and out_png.stat().st_size > 0:
            return str(out_png)
    except Exception:
        pass
    return ""


def pdf_info_and_text(path: str, page: int = 1, want_text: bool = True) -> tuple[int, str]:
    pages = 0
    pdfinfo = which("pdfinfo")
    if pdfinfo:
        try:
            res = subprocess.run(
                [pdfinfo, "--", path],
                capture_output=True,
                text=True,
                timeout=3,
                check=False,
            )
            for line in res.stdout.splitlines():
                if line.startswith("Pages:"):
                    pages = int(line.split(":", 1)[1].strip())
                    break
        except Exception:
            pass
    excerpt = ""
    if want_text:
        pdftotext = which("pdftotext")
        if pdftotext:
            try:
                p = max(1, page)
                res = subprocess.run(
                    [pdftotext, "-q", "-f", str(p), "-l", str(min(p + 1, max(p, pages or p))), "--", path, "-"],
                    capture_output=True,
                    text=True,
                    timeout=3,
                    check=False,
                )
                excerpt = clean_excerpt(res.stdout, max_chars=2400)
            except Exception:
                pass
    return pages, excerpt


def clean_excerpt(text: str, max_chars: int = 1800) -> str:
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    lines = [re.sub(r"[ \t]+", " ", ln).strip() for ln in text.split("\n")]
    out: list[str] = []
    blank = False
    for ln in lines:
        if not ln:
            if not blank and out:
                out.append("")
                blank = True
        else:
            out.append(ln)
            blank = False
    joined = "\n".join(out).strip()
    if len(joined) > max_chars:
        joined = joined[:max_chars].rstrip() + "…"
    return joined


def extract_zip_thumbnail(zf: zipfile.ZipFile, path: str, st: os.stat_result) -> str:
    candidates = [
        "Thumbnails/thumbnail.png",
        "docProps/thumbnail.png",
        "docProps/thumbnail.jpeg",
        "docProps/thumbnail.jpg",
        "thumbnail.png",
    ]
    names = set(zf.namelist())
    for cand in candidates:
        if cand in names:
            ext = Path(cand).suffix.lower() or ".png"
            key = file_cache_key(path, st, 1, 0)
            out_path = thumb_cache_dir() / f"doc-{key}{ext}"
            if not (out_path.is_file() and out_path.stat().st_size > 0):
                try:
                    data = safe_zip_read(zf, cand)
                    if len(data) > 64:
                        out_path.write_bytes(data)
                except Exception:
                    return ""
            if out_path.is_file() and out_path.stat().st_size > 0:
                return str(out_path)
    return ""


def xml_paragraph_text(xml_bytes: bytes, para_tags: tuple[str, ...]) -> str:
    try:
        root = ET.fromstring(xml_bytes)
    except Exception:
        return ""
    paras: list[str] = []
    for elem in root.iter():
        local = elem.tag.rsplit("}", 1)[-1]
        if local in para_tags:
            txt = "".join(t for t in elem.itertext()).strip()
            if txt:
                paras.append(txt)
            if len(paras) >= 80:
                break
    return "\n".join(paras)


def extract_office_preview(path: str, ext: str, st: os.stat_result, max_chars: int = 2000) -> tuple[str, str, int]:
    """Returns (thumb_path, excerpt, page_or_slide_count)."""
    if ext == ".rtf":
        try:
            raw = Path(path).read_bytes()[:65536].decode("latin-1", "ignore")
            # Strip RTF groups/controls lightly
            txt = re.sub(r"\\'[0-9a-fA-F]{2}", " ", raw)
            txt = re.sub(r"\\par[d]?\b", "\n", txt)
            txt = re.sub(r"\\[a-zA-Z]+-?\d* ?", "", txt)
            txt = txt.replace("{", "").replace("}", "")
            return "", clean_excerpt(txt, max_chars), 0
        except Exception:
            return "", "", 0

    thumb = ""
    excerpt = ""
    count = 0
    try:
        with zipfile.ZipFile(path, "r") as zf:
            thumb = extract_zip_thumbnail(zf, path, st)
            names = zf.namelist()
            if ext == ".docx":
                if "word/document.xml" in names:
                    excerpt = clean_excerpt(xml_paragraph_text(safe_zip_read(zf, "word/document.xml"), ("p",)), max_chars)
                if "docProps/app.xml" in names:
                    m = re.search(rb"<Pages>(\d+)</Pages>", safe_zip_read(zf, "docProps/app.xml"))
                    if m:
                        count = int(m.group(1))
            elif ext in (".odt", ".odp", ".ods"):
                if "content.xml" in names:
                    excerpt = clean_excerpt(xml_paragraph_text(safe_zip_read(zf, "content.xml"), ("p", "h", "table-row")), max_chars)
                if "meta.xml" in names:
                    m = re.search(rb'meta:page-count="(\d+)"', safe_zip_read(zf, "meta.xml"))
                    if m:
                        count = int(m.group(1))
            elif ext == ".pptx":
                slides = sorted(
                    [n for n in names if re.match(r"^ppt/slides/slide\d+\.xml$", n)],
                    key=lambda n: int(re.search(r"(\d+)", n).group(1)),
                )
                count = len(slides)
                chunks: list[str] = []
                for idx, sl in enumerate(slides[:6], 1):
                    txt = xml_paragraph_text(safe_zip_read(zf, sl), ("p",))
                    if txt:
                        chunks.append(f"Slide {idx}\n{txt}")
                excerpt = clean_excerpt("\n\n".join(chunks), max_chars)
            elif ext == ".xlsx":
                sheets = [n for n in names if re.match(r"^xl/worksheets/sheet\d+\.xml$", n)]
                count = len(sheets)
                if "xl/sharedStrings.xml" in names:
                    raw_ss = safe_zip_read(zf, "xl/sharedStrings.xml")
                    if raw_ss:
                        root = ET.fromstring(raw_ss)
                        vals = ["".join(si.itertext()).strip() for si in root.iter() if si.tag.rsplit("}", 1)[-1] == "si"]
                        vals = [v for v in vals if v][:80]
                        excerpt = clean_excerpt(" · ".join(vals), max_chars)
            elif ext == ".epub":
                htmls = [n for n in names if n.lower().endswith((".xhtml", ".html", ".htm"))][:6]
                count = len([n for n in names if n.lower().endswith((".xhtml", ".html", ".htm"))])
                chunks = []
                for h in htmls:
                    raw = safe_zip_read(zf, h).decode("utf-8", "ignore")
                    stripped = html.unescape(re.sub(r"<[^>]+>", " ", raw))
                    if stripped.strip():
                        chunks.append(stripped)
                excerpt = clean_excerpt("\n\n".join(chunks), max_chars)
    except Exception:
        pass
    return thumb, excerpt, count


def parse_desktop_file(path: str) -> dict[str, str]:
    info: dict[str, str] = {"name": "", "icon": "", "exec": "", "comment": "", "type": ""}
    in_entry = False
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            for line in f:
                s = line.strip()
                if not s or s.startswith("#"):
                    continue
                if s.startswith("["):
                    in_entry = (s == "[Desktop Entry]")
                    continue
                if not in_entry or "=" not in s:
                    continue
                k, v = s.split("=", 1)
                k = k.strip()
                v = v.strip()
                if k == "Name" and not info["name"]:
                    info["name"] = v
                elif k == "Icon" and not info["icon"]:
                    info["icon"] = v
                elif k == "Exec" and not info["exec"]:
                    info["exec"] = v
                elif k == "Comment" and not info["comment"]:
                    info["comment"] = v
                elif k == "Type" and not info["type"]:
                    info["type"] = v
    except Exception:
        pass
    return info


def is_probably_text(path: str, ext: str) -> bool:
    if ext in TEXT_EXTS:
        return True
    name = os.path.basename(path).lower()
    if name in ("makefile", "dockerfile", "readme", "license", "cargo.toml", "cmakelists.txt", "pkgbuild"):
        return True
    mime, _ = mimetypes.guess_type(path)
    if mime and (mime.startswith("text/") or mime in ("application/json", "application/xml", "application/javascript")):
        return True
    try:
        with open(path, "rb") as f:
            sample = f.read(1024)
        if not sample:
            return True
        if b"\x00" in sample:
            return False
        sample.decode("utf-8")
        return True
    except Exception:
        return False


def read_text_excerpt(path: str, max_chars: int = 2400) -> str:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            raw = f.read(max_chars + 400)
        return clean_excerpt(raw, max_chars)
    except Exception:
        return ""


def inspect_entry(
    path: str,
    want_thumb: bool = True,
    want_text: bool = True,
    page: int = 1,
    scale: int = 360,
    max_chars: int = 2000,
) -> dict[str, Any]:
    p = Path(path)
    name = p.name or str(p)
    ext = p.suffix.lower()
    try:
        st = p.stat()
    except OSError:
        return {
            "name": name,
            "path": str(p),
            "kind": "missing",
            "isDir": False,
            "format": ext.lstrip(".").upper(),
            "size": 0,
            "sizeText": "",
            "mtime": 0,
            "thumbPath": "",
            "excerpt": "",
            "lines": [],
            "pageCount": 0,
            "icon": "",
            "exec": "",
            "childCount": 0,
        }

    is_dir = stat.S_ISDIR(st.st_mode)
    base: dict[str, Any] = {
        "name": name,
        "displayName": name,
        "path": str(p),
        "kind": "file",
        "isDir": is_dir,
        "format": ext.lstrip(".").upper() if ext else "FILE",
        "size": 0 if is_dir else st.st_size,
        "sizeText": "" if is_dir else human_size(st.st_size),
        "mtime": int(st.st_mtime),
        "thumbPath": "",
        "excerpt": "",
        "lines": [],
        "pageCount": 0,
        "icon": "",
        "exec": "",
        "childCount": 0,
    }

    if is_dir:
        base["kind"] = "dir"
        base["format"] = "DIR"
        children: list[str] = []
        count = 0
        try:
            with os.scandir(path) as it:
                for entry in it:
                    if entry.name.startswith("."):
                        continue
                    count += 1
                    if len(children) < 12:
                        children.append(entry.name + ("/" if entry.is_dir(follow_symlinks=False) else ""))
                    if count >= 200:
                        break
        except OSError:
            pass
        base["childCount"] = count
        base["sizeText"] = f"{count} item" + ("" if count == 1 else "s")
        base["lines"] = sorted(children)[:8]
        base["excerpt"] = "\n".join(sorted(children))
        return base

    if ext == ".desktop":
        info = parse_desktop_file(str(p))
        base["kind"] = "desktop"
        base["format"] = "APP"
        if info["name"]:
            base["displayName"] = info["name"]
        base["icon"] = info["icon"]
        base["exec"] = info["exec"]
        base["excerpt"] = info["comment"] or info["exec"]
        return base

    if ext in IMAGE_EXTS:
        base["kind"] = "image"
        base["thumbPath"] = str(p)
        return base

    if ext in PDF_EXTS:
        base["kind"] = "pdf"
        base["format"] = "PDF"
        if want_thumb:
            base["thumbPath"] = render_pdf_thumb(str(p), st, page=page, scale=scale)
        pages, excerpt = pdf_info_and_text(str(p), page=page, want_text=want_text)
        base["pageCount"] = pages
        base["excerpt"] = excerpt
        base["lines"] = [ln for ln in excerpt.splitlines() if ln][:8]
        return base

    if ext in PS_EXTS:
        base["kind"] = "pdf"
        if want_thumb:
            base["thumbPath"] = render_ps_thumb(str(p), st, scale=scale)
        return base

    if ext in OFFICE_EXTS:
        base["kind"] = "doc"
        thumb, excerpt, count = extract_office_preview(str(p), ext, st, max_chars=max_chars)
        base["thumbPath"] = thumb
        base["excerpt"] = excerpt
        base["pageCount"] = count
        base["lines"] = [ln for ln in excerpt.splitlines() if ln][:8]
        return base

    if ext in VIDEO_EXTS:
        base["kind"] = "video"
        return base

    if ext in AUDIO_EXTS:
        base["kind"] = "audio"
        return base

    if ext in ARCHIVE_EXTS:
        base["kind"] = "archive"
        if want_text and ext == ".zip":
            try:
                with zipfile.ZipFile(path, "r") as zf:
                    names = zf.namelist()[:30]
                    base["lines"] = names[:8]
                    base["excerpt"] = "\n".join(names)
            except Exception:
                pass
        return base

    if is_probably_text(str(p), ext):
        base["kind"] = "doc"
        if not ext:
            base["format"] = "TXT"
        excerpt = read_text_excerpt(str(p), max_chars=max_chars) if want_text else ""
        base["excerpt"] = excerpt
        base["lines"] = [ln for ln in excerpt.splitlines() if ln][:8]
        return base

    return base


def cmd_list(args: argparse.Namespace) -> None:
    target = os.path.expanduser(args.path)
    p = Path(target)
    if not p.is_dir():
        print(json.dumps({"ok": False, "error": "Not a directory", "path": target, "entries": []}))
        return

    raw_entries: list[tuple[bool, str, Path]] = []
    try:
        with os.scandir(p) as it:
            for e in it:
                if not args.show_hidden and e.name.startswith("."):
                    continue
                try:
                    is_d = e.is_dir(follow_symlinks=True)
                except OSError:
                    is_d = False
                raw_entries.append((not is_d, e.name.lower(), Path(e.path)))
    except OSError as exc:
        print(json.dumps({"ok": False, "error": str(exc), "path": str(p), "entries": []}))
        return

    raw_entries.sort(key=lambda t: (t[0], t[1]))
    total = len(raw_entries)
    entries: list[dict[str, Any]] = []
    pdf_rendered = 0
    for _, _, ep in raw_entries[: args.limit]:
        ext = ep.suffix.lower()
        # Keep folder refresh snappy: render up to 16 PDFs per pass (cached ones are instant anyway)
        allow_thumb = args.thumbs and (ext not in PDF_EXTS or pdf_rendered < 16)
        item = inspect_entry(
            str(ep),
            want_thumb=allow_thumb,
            want_text=(ext in OFFICE_EXTS or ext in TEXT_EXTS or ext == ".desktop"),
            page=1,
            scale=args.thumb_scale,
            max_chars=480,
        )
        if ext in PDF_EXTS and item.get("thumbPath"):
            pdf_rendered += 1
        entries.append(item)

    parent = str(p.parent) if p.parent != p else ""
    print(json.dumps({
        "ok": True,
        "path": str(p),
        "parent": parent,
        "name": p.name or str(p),
        "total": total,
        "entries": entries,
    }))


def cmd_file(args: argparse.Namespace) -> None:
    target = os.path.expanduser(args.path)
    item = inspect_entry(
        target,
        want_thumb=True,
        want_text=True,
        page=args.page,
        scale=args.scale,
        max_chars=4000,
    )
    print(json.dumps(item))


def main() -> None:
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_list = sub.add_parser("list")
    p_list.add_argument("path")
    p_list.add_argument("--show-hidden", action="store_true")
    p_list.add_argument("--limit", type=int, default=48)
    p_list.add_argument("--thumbs", action="store_true")
    p_list.add_argument("--thumb-scale", type=int, default=280)
    p_list.set_defaults(func=cmd_list)

    p_file = sub.add_parser("file")
    p_file.add_argument("path")
    p_file.add_argument("--page", type=int, default=1)
    p_file.add_argument("--scale", type=int, default=600)
    p_file.set_defaults(func=cmd_file)

    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
