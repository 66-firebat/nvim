# =============================================================================
#  Makefile — keybind conformance gate
#
#    make test    run the headless spec suite (exit 1 on any failure)
#    make lint    (optional) stylua-check the config
# =============================================================================
.PHONY: test lint

test:
	@nvim --headless -l tests/run.lua

lint:
	@stylua --check lua/ tests/ 2>/dev/null || echo "(stylua not installed; skipping)"
