# dshell

Reproducible Arch Linux + **Hyprland** + **Quickshell** desktop shell and dotfiles, paired with **[dtheme](https://github.com/oarabilekoore/dtheme)** (adaptive theming & SDDM sync) and **[dsearch](https://github.com/oarabilekoore/dsearch)** (local hybrid search, semantic vision & OCR).

## Quick Start (Fresh Arch Linux Install)

```sh
mkdir -p ~/Projects
git clone https://github.com/oarabilekoore/dshell.git ~/Projects/dshell
cd ~/Projects/dshell

# Full reproducible setup: Arch packages + dtheme/dsearch + configs + systemd services
./install.sh --all

# Optional: install the synced SDDM lockscreen theme (matches Quickshell LockScreen.qml)
./install.sh --sddm
```

Preview what the installer will do without changing anything:

```sh
./install.sh --all --dry-run
```

## Repository Layout

Each config directory maps directly to `~/.config/<name>`:

| Path | Purpose |
| --- | --- |
| [`install.sh`](install.sh) | Modular bootstrap script (`--all`, `--packages`, `--companions`, `--configs`, `--services`, `--sddm`, `--dry-run`) |
| [`packages/`](packages/) | Official Arch package manifest (`pacman.txt`) and optional hardware/AUR packages (`aur.txt`) |
| [`quickshell/`](quickshell/) | Modular Quickshell desktop shell (`bar/`, `modules/`, `popups/panels/`, `services/`, `overlays/`, `launcher/`, `widgets/`, `scripts/`, `docs/`) |
| [`hypr/`](hypr/) | Hyprland Lua configuration (`hyprland.lua`, `conf/*`, `hypridle.conf`, `scripts/*`) |
| [`ghostty/`](ghostty/) | Ghostty terminal configuration (`config.ghostty`) |
| [`fish/`](fish/) | Fish shell configuration (`config.fish`, `conf.d/`, `completions/`) |
| [`environment.d/`](environment.d/) | Systemd user session environment (`10-mesa-egl.conf`, `20-memory.conf`, `90-w11cursors.conf`) |
| [`gtk-3.0/`](gtk-3.0/) & [`gtk-4.0/`](gtk-4.0/) | GTK theme imports & cursor settings |
| [`btop/`](btop/) | `btop` system monitor configuration |
| [`xdg-desktop-portal/`](xdg-desktop-portal/) | Hyprland/GTK portal preferences for screen-sharing, file dialogs & dark mode |

### Privacy & Excluded Files

Private and per-machine configs are **never** committed:
- No browser profiles or extensions (Firefox / Chromium / Mozilla)
- No chat, cloud, or account configs (Discord, SSH, GPG, GitHub CLI, Spotifast/Zapfast tokens)
- No machine-local or generated state (`quickshell/settings.json`, `quickshell/palette.json`, `hypr/conf/colors.lua`, `ghostty/colors`, `gtk-*/colors-material.css`, `fish/fish_variables`) — these are regenerated cleanly by `dtheme` and Quickshell on first run.

## Day-to-Day Workflow

```sh
# Pull live edits from ~/.config/* back into ~/Projects/dshell
make -C ~/Projects/dshell sync

# Deploy repo changes to ~/.config/* and rebuild native helpers
make -C ~/Projects/dshell install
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
