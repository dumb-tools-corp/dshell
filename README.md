# dshell

Personal Arch Linux + **Hyprland** + **Quickshell** desktop shell and dotfiles, paired with **[dtheme](https://github.com/oarabilekoore/dtheme)** (adaptive theming & SDDM sync) and **[dsearch](https://github.com/oarabilekoore/dsearch)** (local hybrid search, semantic vision & OCR).

## Repository Layout

Each top-level directory maps directly to `~/.config/<name>`:

| Directory | Purpose |
| --- | --- |
| [`quickshell/`](quickshell/) | Modular Quickshell desktop shell (`bar/`, `modules/`, `popups/panels/`, `services/`, `overlays/`, `launcher/`, `widgets/`, `scripts/`, `docs/`) |
| [`hypr/`](hypr/) | Hyprland Lua configuration (`hyprland.lua`, `conf/*`, `hypridle.conf`, `scripts/*`) |
| [`ghostty/`](ghostty/) | Ghostty terminal configuration (`config.ghostty`) |
| [`fish/`](fish/) | Fish shell configuration (`config.fish`, `conf.d/`, `completions/`) |
| [`environment.d/`](environment.d/) | Systemd user session environment (`10-mesa-egl.conf`, `20-memory.conf`, `90-w11cursors.conf`) |
| [`gtk-3.0/`](gtk-3.0/) & [`gtk-4.0/`](gtk-4.0/) | GTK theme imports & cursor settings |
| [`btop/`](btop/) | `btop` system monitor configuration |

Per-machine and theme-generated files (`quickshell/settings.json`, `quickshell/palette.json`, `hypr/conf/colors.lua`, `ghostty/colors`, `gtk-*/colors-material.css`, `fish/fish_variables`) are intentionally excluded and regenerated automatically by `dtheme`.

## Install & Sync Workflow

```sh
# Deploy configs into ~/.config/ (preserves existing per-machine files) and build native helpers
make install

# Pull live edits from ~/.config/{quickshell,hypr,...} back into this repository
make sync
```

## Documentation

- [Quickshell overview](quickshell/README.md)
- [Shell architecture & developer guide](quickshell/docs/ARCHITECTURE.md)
- [Theming guide](quickshell/docs/THEMING.md) (managed by [dtheme](https://github.com/oarabilekoore/dtheme))
- [Launcher guide](quickshell/docs/LAUNCHER.md)
- [Bangs guide](quickshell/docs/BANGS.md)
- [Notifications guide](quickshell/docs/NOTIFICATIONS.md)
- [Performance notes](quickshell/docs/PERFORMANCE.md)

## Companion Projects

- **[dtheme](https://github.com/oarabilekoore/dtheme)** — inspiration-driven CAM16/HCT palette generator, template renderer, Firefox live extension, and SDDM lockscreen sync.
- **[dsearch](https://github.com/oarabilekoore/dsearch)** — local Rust indexer, hybrid/semantic search, calendar, and OCR backend for the launcher.
