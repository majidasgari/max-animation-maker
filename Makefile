.PHONY: import run run-compat editor test check clean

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

clean:
	rm -rf .godot build dist
