#!/usr/bin/env bash
# Reproducible installer for dshell (Arch Linux + Hyprland + Quickshell)
# Usage:
#   ./install.sh --all         Full install (packages + companions + configs + services)
#   ./install.sh --packages    Install Arch packages from packages/pacman.txt (+ optional AUR)
#   ./install.sh --companions  Clone & build dtheme and dsearch into ~/Projects/
#   ./install.sh --configs     Deploy config folders to ~/.config/ & build native shell helpers
#   ./install.sh --services    Enable NetworkManager, bluetooth, upower, power-profiles-daemon, sddm
#   ./install.sh --sddm        Install the synced SDDM lockscreen theme via dtheme (requires sudo)
#   ./install.sh --dry-run     Print actions without executing them
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECTS_DIR="${PROJECTS_DIR:-$HOME/Projects}"

DO_PACKAGES=0
DO_COMPANIONS=0
DO_CONFIGS=0
DO_SERVICES=0
DO_SDDM=0
DRY_RUN=0

usage() {
    cat <<'EOF'
dshell installer — reproduce this Hyprland + Quickshell desktop on Arch Linux

Usage: ./install.sh [OPTIONS]

Options:
  --all          Run --packages, --companions, --configs, and --services
  --packages     Install official packages (packages/pacman.txt) and optional AUR packages
  --companions   Clone & install companion tools (dtheme, dsearch) into ~/Projects/
  --configs      Deploy non-private configs into ~/.config/ and build native helpers
  --services     Enable core systemd services (NetworkManager, bluetooth, upower, power-profiles-daemon, sddm)
  --sddm         Run dtheme's SDDM lockscreen theme installer (sudo)
  --dry-run      Show what would run without making changes
  -h, --help     Show this help message

If no option is provided, --configs is run by default.
EOF
}

run() {
    if [[ "$DRY_RUN" -eq 1 ]]; then
        printf '[dry-run] %s\n' "$*"
    else
        "$@"
    fi
}

if [[ $# -eq 0 ]]; then
    DO_CONFIGS=1
fi

while [[ $# -gt 0 ]]; do
    case "$1" in
        --all)
            DO_PACKAGES=1
            DO_COMPANIONS=1
            DO_CONFIGS=1
            DO_SERVICES=1
            ;;
        --packages)   DO_PACKAGES=1 ;;
        --companions) DO_COMPANIONS=1 ;;
        --configs)    DO_CONFIGS=1 ;;
        --services)   DO_SERVICES=1 ;;
        --sddm)       DO_SDDM=1 ;;
        --dry-run)    DRY_RUN=1 ;;
        -h|--help)    usage; exit 0 ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
    shift
done

install_packages() {
    if ! command -v pacman >/dev/null 2>&1; then
        echo "Warning: pacman not found; skipping Arch package installation." >&2
        return 0
    fi
    echo "==> Installing official Arch packages from packages/pacman.txt..."
    mapfile -t pkgs < <(grep -vE '^\s*(#|$)' "${REPO_DIR}/packages/pacman.txt")
    run sudo pacman -S --needed --noconfirm "${pkgs[@]}"

    local aur_helper=""
    if command -v yay >/dev/null 2>&1; then
        aur_helper="yay"
    elif command -v paru >/dev/null 2>&1; then
        aur_helper="paru"
    fi

    if [[ -n "$aur_helper" && -f "${REPO_DIR}/packages/aur.txt" ]]; then
        local aur_pkgs=()
        while IFS= read -r pkg; do
            [[ -z "$pkg" || "$pkg" == \#* ]] && continue
            # Only install acer-wmi-battery-dkms on Acer machines
            if [[ "$pkg" == "acer-wmi-battery-dkms" ]]; then
                if ! grep -qi 'acer' /sys/devices/virtual/dmi/id/sys_vendor 2>/dev/null; then
                    echo "==> Skipping $pkg (non-Acer hardware detected)"
                    continue
                fi
            fi
            aur_pkgs+=("$pkg")
        done < "${REPO_DIR}/packages/aur.txt"

        if [[ ${#aur_pkgs[@]} -gt 0 ]]; then
            echo "==> Installing optional AUR packages via ${aur_helper}: ${aur_pkgs[*]}"
            run "$aur_helper" -S --needed --noconfirm "${aur_pkgs[@]}"
        fi
    else
        echo "==> No AUR helper (yay/paru) detected; optional AUR packages listed in packages/aur.txt were skipped."
    fi
}

install_companions() {
    run mkdir -p "$PROJECTS_DIR"

    # 1. dtheme — adaptive theming engine + SDDM sync
    if [[ ! -d "${PROJECTS_DIR}/dtheme/.git" ]]; then
        echo "==> Cloning oarabilekoore/dtheme into ${PROJECTS_DIR}/dtheme..."
        run git clone https://github.com/oarabilekoore/dtheme.git "${PROJECTS_DIR}/dtheme"
    else
        echo "==> Updating ${PROJECTS_DIR}/dtheme..."
        run git -C "${PROJECTS_DIR}/dtheme" pull --ff-only || true
    fi
    echo "==> Building & installing dtheme..."
    run make -C "${PROJECTS_DIR}/dtheme" install

    # 2. dsearch — local hybrid search, calendar & OCR backend (optional if cargo is installed)
    if [[ ! -d "${PROJECTS_DIR}/dsearch/.git" ]]; then
        echo "==> Cloning oarabilekoore/dsearch into ${PROJECTS_DIR}/dsearch..."
        run git clone https://github.com/oarabilekoore/dsearch.git "${PROJECTS_DIR}/dsearch"
    fi
    if command -v cargo >/dev/null 2>&1 && [[ -f "${PROJECTS_DIR}/dsearch/Cargo.toml" ]]; then
        echo "==> Building & installing dsearch (Rust)..."
        run cargo install --path "${PROJECTS_DIR}/dsearch" --locked || true
    else
        echo "==> Note: Install Rust/cargo to build dsearch from ${PROJECTS_DIR}/dsearch (see dsearch README)."
    fi
}

install_configs() {
    echo "==> Deploying dshell configs to ~/.config/ and building native helpers..."
    run make -C "$REPO_DIR" install

    # Generate initial theme files if dtheme is already installed
    if command -v dtheme >/dev/null 2>&1; then
        echo "==> Initializing dtheme palette..."
        run dtheme init || true
        run dtheme apply || true
    fi
}

enable_services() {
    echo "==> Enabling core systemd services (without restarting the active session)..."
    for svc in NetworkManager.service bluetooth.service upower.service power-profiles-daemon.service; do
        if systemctl list-unit-files "$svc" >/dev/null 2>&1; then
            run sudo systemctl enable "$svc" || true
        fi
    done

    if systemctl list-unit-files sddm.service >/dev/null 2>&1; then
        run sudo systemctl unmask display-manager.service 2>/dev/null || true
        run sudo systemctl enable sddm.service
        run sudo systemctl set-default graphical.target
    fi
}

install_sddm_theme() {
    local sddm_script=""
    if [[ -x "${PROJECTS_DIR}/dtheme/sddm/install-sddm.sh" ]]; then
        sddm_script="${PROJECTS_DIR}/dtheme/sddm/install-sddm.sh"
    elif [[ -x "$HOME/.config/theme/sddm/install-sddm.sh" ]]; then
        sddm_script="$HOME/.config/theme/sddm/install-sddm.sh"
    fi

    if [[ -n "$sddm_script" ]]; then
        echo "==> Installing synced SDDM lockscreen theme via ${sddm_script}..."
        run sudo "$sddm_script"
    else
        echo "Warning: install-sddm.sh not found. Run ./install.sh --companions first." >&2
    fi
}

[[ "$DO_PACKAGES"   -eq 1 ]] && install_packages
[[ "$DO_COMPANIONS" -eq 1 ]] && install_companions
[[ "$DO_CONFIGS"    -eq 1 ]] && install_configs
[[ "$DO_SERVICES"   -eq 1 ]] && enable_services
[[ "$DO_SDDM"       -eq 1 ]] && install_sddm_theme

echo "==> Done!"
