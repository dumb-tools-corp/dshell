#!/usr/bin/env python3
"""Open the native XDG Desktop Portal folder chooser (directory mode) and print JSON paths.

Falls back to zenity --file-selection --directory if the D-Bus portal is unavailable.
"""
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


def pick_via_portal() -> list[str] | None:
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

        def on_response(response_code, results):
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

        options = dbus.Dictionary(
            {
                "handle_token": dbus.String(token),
                "directory": dbus.Boolean(True),
                "multiple": dbus.Boolean(True),
                "modal": dbus.Boolean(True),
                "accept_label": dbus.String("Add to Desktop"),
            },
            signature="sv",
        )
        chooser.OpenFile("", "Add Folder to Desktop", options)
        loop.run()
        return list(result["paths"])  # type: ignore[arg-type]
    except Exception:
        return None


def pick_via_zenity() -> list[str]:
    try:
        res = subprocess.run(
            [
                "zenity",
                "--file-selection",
                "--directory",
                "--multiple",
                "--separator=\n",
                "--title=Add Folder to Desktop",
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if res.returncode != 0:
            return []
        out = []
        for line in res.stdout.splitlines():
            p = uri_to_dir(line)
            if p and p not in out:
                out.append(p)
        return out
    except Exception:
        return []


def main() -> int:
    paths = pick_via_portal()
    if paths is None:
        paths = pick_via_zenity()
    print(json.dumps({"paths": paths}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
