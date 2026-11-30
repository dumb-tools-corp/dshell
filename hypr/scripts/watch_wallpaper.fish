#!/usr/bin/env fish
# Persistent dtheme launcher for Arch + Hyprland + awww.
# Commands: dtheme init | preset | strength | light | dark | toggle | status | info | apply | watch

set -l controller (command -s dtheme; or echo "$HOME/.local/bin/dtheme")

if not test -x "$controller"
    echo "dtheme: missing executable $controller" >&2
    exit 1
end

if test (count $argv) -eq 0
    exec "$controller" watch
else
    exec "$controller" $argv
end
