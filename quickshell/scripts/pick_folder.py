#!/usr/bin/env python3
"""Open the native XDG Desktop Portal folder chooser (directory mode) and print JSON paths.

Falls back to zenity --file-selection --directory if the D-Bus portal is unavailable.

Optional CLI flags:
  --single            Select a single folder (default: multiple)
  --title <text>      Dialog title (default: "Add Folder to Desktop")
  --accept <text>     Accept button label (default: "Add to Desktop" or "Select" with --single)
  --current <path>    Initial directory to open in the native chooser
"""
import argparse
import json
import os
import subprocess
import sys
import urllib.parse


def uri_to_dir(uri: str) -> str:
    s = (uri or "").strip()
    if s.startswith("file://"):
        s = urllib.parse.unquote(urllib.parse.urlparse(s).path)
    s = os.path.expanduser(s)
    if s and os.path.isdir(s):
        return os.path.normpath(s)
    return ""


def pick_via_portal(title: str, accept_label: str, multiple: bool, current_dir: str) -> list[str] | None:
    try:
        import dbus
        from dbus.mainloop.glib import DBusGMainLoop
        from gi.repository import GLib
    except Exception:
        return None

    try:
        DBusGMainLoop(set_as_default=True)
        bus = dbus.SessionBus()
        portal = bus.get_object(
            "org.freedesktop.portal.Desktop",
            "/org/freedesktop/portal/desktop",
        )
        chooser = dbus.Interface(portal, "org.freedesktop.portal.FileChooser")

        result: dict[str, object] = {"done": False, "paths": []}
        loop = GLib.MainLoop()

        token = f"quickshell_folder_{os.getpid()}"
        sender = bus.get_unique_name().lstrip(":").replace(".", "_")
        req_path = f"/org/freedesktop/portal/desktop/request/{sender}/{token}"
        timeout_id = 0

        def on_timeout():
            if loop.is_running():
                loop.quit()
            return False

        def on_response(response_code, results):
            nonlocal timeout_id
            if timeout_id:
                try:
                    GLib.source_remove(timeout_id)
                except Exception:
                    pass
                timeout_id = 0
            if int(response_code) == 0 and "uris" in results:
                out = []
                for u in results["uris"]:
                    p = uri_to_dir(str(u))
                    if p and p not in out:
                        out.append(p)
                result["paths"] = out
            result["done"] = True
            loop.quit()

        bus.add_signal_receiver(
            on_response,
            dbus_interface="org.freedesktop.portal.Request",
            signal_name="Response",
            path=req_path,
        )

        opts_map: dict[str, object] = {
            "handle_token": dbus.String(token),
            "directory": dbus.Boolean(True),
            "multiple": dbus.Boolean(multiple),
            "modal": dbus.Boolean(True),
            "accept_label": dbus.String(accept_label),
        }
        cur = os.path.expanduser(current_dir) if current_dir else ""
        if cur and os.path.isdir(cur):
            opts_map["current_folder"] = dbus.ByteArray(os.fsencode(cur) + b"\x00")

        options = dbus.Dictionary(opts_map, signature="sv")
        chooser.OpenFile("", title, options)
        timeout_id = GLib.timeout_add_seconds(120, on_timeout)
        loop.run()
        paths = list(result["paths"])  # type: ignore[arg-type]
        return paths[:1] if (not multiple and paths) else paths
    except Exception:
        return None


def pick_via_zenity(title: str, multiple: bool, current_dir: str) -> list[str]:
    try:
        cmd = ["zenity", "--file-selection", "--directory", f"--title={title}"]
        if multiple:
            cmd.extend(["--multiple", "--separator=\n"])
        cur = os.path.expanduser(current_dir) if current_dir else ""
        if cur and os.path.isdir(cur):
            cmd.append(f"--filename={cur.rstrip('/')}/")
        res = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if res.returncode != 0:
            return []
        out = []
        for line in res.stdout.splitlines():
            p = uri_to_dir(line)
            if p and p not in out:
                out.append(p)
        return out[:1] if (not multiple and out) else out
    except Exception:
        return []


def main() -> int:
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument("--single", action="store_true")
    parser.add_argument("--title", default="")
    parser.add_argument("--accept", default="")
    parser.add_argument("--current", default="")
    args, _ = parser.parse_known_args()

    multiple = not args.single
    title = args.title or ("Select Folder" if args.single else "Add Folder to Desktop")
    accept_label = args.accept or ("Select" if args.single else "Add to Desktop")

    paths = pick_via_portal(title, accept_label, multiple, args.current)
    if paths is None:
        paths = pick_via_zenity(title, multiple, args.current)
    print(json.dumps({"paths": paths}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
