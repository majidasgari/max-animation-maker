.PHONY: import run run-compat editor test check clean export-linux export-windows export-macos export-all

GODOT ?= godot4
CHECK_AGENTS ?= /data/Codes/AGENTS/tools/check-agents.sh

import:
	$(GODOT) --headless --path . --import --quit

run:
	$(GODOT) --path .

run-compat:
	$(GODOT) --path . --rendering-method gl_compatibility

editor:
	$(GODOT) --editor --path .

test:
	@for t in tests/unit/test_*.gd; do \
		echo "Running $$t ..."; \
		$(GODOT) --headless --path . --script "res://$$t" || exit 1; \
	done

check:
	@if [ -f "$(CHECK_AGENTS)" ]; then \
		bash "$(CHECK_AGENTS)" .; \
	else \
		echo "check-agents.sh not found at $(CHECK_AGENTS); skipping"; \
	fi
	$(MAKE) test

export-linux:
	bash tools/build_release.sh linux

export-windows:
	bash tools/build_release.sh windows

export-macos:
	bash tools/build_release.sh macos

export-all:
	bash tools/build_release.sh all

clean:
	rm -rf .godot build dist
