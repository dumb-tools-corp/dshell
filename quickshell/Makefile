# Native helpers used by the shell. `make install` puts them in ~/.local/bin.
#   prgnotifier - volume / brightness / mic notifier (local C helper)
#   dtheme      - inspiration-driven adaptive theme engine in ~/Projects/dtheme (delegated below)
PREFIX     ?= $(HOME)/.local
DTHEME_DIR ?= $(HOME)/Projects/dtheme
CC         ?= cc
CFLAGS     ?= -O2 -Wall -Wextra

LOCAL_TOOLS := prgnotifier

all: $(addprefix build/,$(LOCAL_TOOLS))
	@if [ -f "$(DTHEME_DIR)/Makefile" ]; then $(MAKE) -C "$(DTHEME_DIR)" all; fi

build/%: scripts/%.c
	@mkdir -p build
	$(CC) $(CFLAGS) -o $@ $< -lm

install: $(addprefix build/,$(LOCAL_TOOLS))
	@for t in $(LOCAL_TOOLS); do install -Dm755 build/$$t $(PREFIX)/bin/$$t; done
	@if [ -f "$(DTHEME_DIR)/Makefile" ]; then $(MAKE) -C "$(DTHEME_DIR)" PREFIX="$(PREFIX)" install; fi

clean:
	rm -rf build
	@if [ -f "$(DTHEME_DIR)/Makefile" ]; then $(MAKE) -C "$(DTHEME_DIR)" clean; fi

.PHONY: all install clean
