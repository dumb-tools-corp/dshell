# Native helpers used by the shell. `make install` puts them in ~/.local/bin.
#   dtheme - inspiration-driven adaptive theme engine in ~/Projects/dtheme (delegated below)
# Note: volume / brightness / mic / lock OSD is now handled natively by overlays/OsdOverlay.qml.
PREFIX     ?= $(HOME)/.local
DTHEME_DIR ?= $(HOME)/Projects/dtheme

all:
	@if [ -f "$(DTHEME_DIR)/Makefile" ]; then $(MAKE) -C "$(DTHEME_DIR)" all; fi

install:
	@if [ -f "$(DTHEME_DIR)/Makefile" ]; then $(MAKE) -C "$(DTHEME_DIR)" PREFIX="$(PREFIX)" install; fi

clean:
	rm -rf build
	@if [ -f "$(DTHEME_DIR)/Makefile" ]; then $(MAKE) -C "$(DTHEME_DIR)" clean; fi

.PHONY: all install clean
