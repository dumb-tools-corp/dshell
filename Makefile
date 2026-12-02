# dshell — Hyprland + Quickshell desktop shell & companion dotfiles
#
#   make sync     Pull live edits from ~/.config/{quickshell,hypr,...} into this repo
#   make install  Deploy configs into ~/.config/ (preserving per-machine files) & build helpers

CONFIG_DIR ?= $(HOME)/.config
PREFIX     ?= $(HOME)/.local

RSYNC_COMMON := -a --delete --no-specials --no-devices

.PHONY: sync install install-helpers bootstrap clean

sync:
	@echo "==> Syncing ~/.config/quickshell -> quickshell/"
	@mkdir -p quickshell
	rsync $(RSYNC_COMMON) --copy-links \
		--exclude='.git/' \
		--exclude='build/' \
		--exclude='__pycache__/' \
		--exclude='*.pyc' \
		--exclude='*.bak' \
		--exclude='*.backup' \
		--exclude='*.swp' \
		--exclude='code.patch' \
		--exclude='patches/' \
		--exclude='settings.json' \
		--exclude='palette.json' \
		--exclude='bangs.json' \
		--exclude='snippets.json' \
		"$(CONFIG_DIR)/quickshell/" quickshell/

	@echo "==> Syncing ~/.config/hypr -> hypr/"
	@mkdir -p hypr
	rsync $(RSYNC_COMMON) \
		--exclude='conf/colors.lua' \
		--exclude='colors.lua' \
		--exclude='hyprlock.conf' \
		--exclude='theme-mode' \
		--exclude='plugins/' \
		--exclude='*.bak' \
		"$(CONFIG_DIR)/hypr/" hypr/

	@echo "==> Syncing ~/.config/ghostty -> ghostty/"
	@mkdir -p ghostty
	rsync $(RSYNC_COMMON) \
		--exclude='colors' \
		--exclude='*.bak' \
		"$(CONFIG_DIR)/ghostty/" ghostty/

	@echo "==> Syncing ~/.config/fish -> fish/"
	@mkdir -p fish
	rsync $(RSYNC_COMMON) \
		--exclude='fish_variables' \
		--exclude='/fish' \
		--exclude='*.bak' \
		"$(CONFIG_DIR)/fish/" fish/

	@echo "==> Syncing ~/.config/environment.d -> environment.d/"
	@mkdir -p environment.d
	rsync $(RSYNC_COMMON) \
		--exclude='*.w11bak' \
		--exclude='*.bak' \
		"$(CONFIG_DIR)/environment.d/" environment.d/

	@echo "==> Syncing ~/.config/gtk-3.0 & gtk-4.0"
	@mkdir -p gtk-3.0 gtk-4.0
	rsync $(RSYNC_COMMON) \
		--exclude='colors-material.css' \
		--exclude='bookmarks' \
		--exclude='*.w11bak' \
		"$(CONFIG_DIR)/gtk-3.0/" gtk-3.0/
	rsync $(RSYNC_COMMON) \
		--exclude='colors-material.css' \
		--exclude='bookmarks' \
		--exclude='*.w11bak' \
		"$(CONFIG_DIR)/gtk-4.0/" gtk-4.0/

	@echo "==> Syncing ~/.config/btop -> btop/"
	@mkdir -p btop
	rsync $(RSYNC_COMMON) \
		--exclude='themes/' \
		--exclude='*.bak' \
		"$(CONFIG_DIR)/btop/" btop/

	@echo "==> Syncing ~/.config/xdg-desktop-portal -> xdg-desktop-portal/"
	@mkdir -p xdg-desktop-portal
	rsync $(RSYNC_COMMON) \
		--exclude='*.bak' \
		"$(CONFIG_DIR)/xdg-desktop-portal/" xdg-desktop-portal/

	@echo "==> Syncing ~/.config/systemd/user/quickshell.service -> systemd/user/"
	@mkdir -p systemd/user
	@if [ -f "$(CONFIG_DIR)/systemd/user/quickshell.service" ]; then \
		cp -f "$(CONFIG_DIR)/systemd/user/quickshell.service" systemd/user/quickshell.service; \
	fi

install:
	@for dir in quickshell hypr ghostty fish environment.d gtk-3.0 gtk-4.0 btop xdg-desktop-portal systemd; do \
		if [ -d "$$dir" ]; then \
			echo "==> Deploying $$dir/ -> $(CONFIG_DIR)/$$dir/"; \
			mkdir -p "$(CONFIG_DIR)/$$dir"; \
			rsync -a "$$dir/" "$(CONFIG_DIR)/$$dir/"; \
		fi; \
	done
	@$(MAKE) install-helpers

install-helpers:
	$(MAKE) -C "$(CONFIG_DIR)/quickshell" PREFIX="$(PREFIX)" install

bootstrap:
	./install.sh --all

clean:
	$(MAKE) -C quickshell clean 2>/dev/null || true
