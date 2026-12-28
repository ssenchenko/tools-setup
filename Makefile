# Dotfiles installer — copies configs from this repo to their live locations.
#
#   make install    # install everything (font + nvim + wezterm + zsh + claude)
#   make nvim       # just Neovim config
#   make wezterm    # just WezTerm config
#   make zsh        # just zsh + starship config
#   make claude     # just the Claude Code pause/finish notifications
#   make font       # just the terminal font
#   make starship   # just the starship binary
#
# Existing files are backed up to <file>.bak before being overwritten.

SHELL := /bin/bash

REPO    := $(CURDIR)
HOME    ?= $(shell echo $$HOME)
CONFIG  := $(HOME)/.config

# Copy $1 -> $2, creating the parent dir and backing up any existing target.
define install_file
	@mkdir -p "$(dir $(2))"
	@if [ -e "$(2)" ] && ! cmp -s "$(1)" "$(2)"; then cp "$(2)" "$(2).bak"; echo "  backed up $(2) -> $(2).bak"; fi
	@cp "$(1)" "$(2)"
	@echo "  installed $(2)"
endef

.PHONY: install nvim wezterm zsh claude font starship

install: font starship nvim wezterm zsh claude
	@echo "All configs installed."

# Terminal font. The config references the family name "Cascadia Code NF";
# without it WezTerm falls back to another font and warns on every launch.
FONT_CASK   := font-cascadia-code-nf
FONT_FAMILY := Cascadia Code NF

font:
	@echo "==> font -> $(FONT_FAMILY)"
	@if system_profiler SPFontsDataType 2>/dev/null | grep -qF "Family: $(FONT_FAMILY)"; then \
		echo "  $(FONT_FAMILY) already installed"; \
	elif command -v brew >/dev/null 2>&1; then \
		brew install --cask $(FONT_CASK) && echo "  installed $(FONT_CASK)"; \
	else \
		echo "  WARNING: $(FONT_FAMILY) is missing and Homebrew was not found."; \
		echo "           Install it manually, or WezTerm will warn about the font on startup."; \
	fi

# Starship prompt binary. ~/.config/zsh/custom.zsh calls `starship init zsh`,
# so without it every new shell prints "command not found: starship".
starship:
	@echo "==> starship"
	@if command -v starship >/dev/null 2>&1; then \
		echo "  starship already installed ($$(command -v starship))"; \
	elif command -v brew >/dev/null 2>&1; then \
		brew install starship && echo "  installed starship"; \
	else \
		echo "  WARNING: starship is missing and Homebrew was not found."; \
		echo "           Install it from https://starship.rs, and make sure"; \
		echo "           'eval \"$$(/opt/homebrew/bin/brew shellenv)\"' is in ~/.zprofile."; \
	fi

nvim:
	@echo "==> nvim -> $(CONFIG)/nvim"
	$(call install_file,$(REPO)/nvim/init.lua,$(CONFIG)/nvim/init.lua)
	$(call install_file,$(REPO)/nvim/lazy-lock.json,$(CONFIG)/nvim/lazy-lock.json)
	$(call install_file,$(REPO)/nvim/README.md,$(CONFIG)/nvim/README.md)

wezterm:
	@echo "==> wezterm -> $(HOME)/.wezterm.lua"
	$(call install_file,$(REPO)/wezterm/.wezterm.lua,$(HOME)/.wezterm.lua)

# Installed location of the sourced snippet, and the exact line we add to ~/.zshrc.
ZSH_SNIPPET := $(CONFIG)/zsh/custom.zsh
ZSH_SOURCE_LINE := [ -f "$$HOME/.config/zsh/custom.zsh" ] && source "$$HOME/.config/zsh/custom.zsh"

zsh:
	@echo "==> zsh -> $(CONFIG)"
	$(call install_file,$(REPO)/zsh/starship.toml,$(CONFIG)/starship.toml)
	$(call install_file,$(REPO)/zsh/custom.zsh,$(ZSH_SNIPPET))
	@# Append the source line to ~/.zshrc only once — never overwrites the file.
	@touch "$(HOME)/.zshrc"
	@if grep -qF '.config/zsh/custom.zsh' "$(HOME)/.zshrc"; then \
		echo "  ~/.zshrc already sources the snippet — left untouched"; \
	else \
		printf '\n# nvim-setup: load portable zsh customizations\n%s\n' '$(ZSH_SOURCE_LINE)' >> "$(HOME)/.zshrc"; \
		echo "  appended source line to ~/.zshrc"; \
	fi
	@echo "  note: the starship binary itself is installed by the 'starship' target"

# Claude Code notifications: flag the WezTerm tab when Claude needs input
# (permission / a question) or finishes its turn. The script does the talking
# (see claude/notify.sh); here we only merge the two hooks that call it into
# ~/.claude/settings.json, leaving every other setting in that file alone.
CLAUDE_NOTIFY   := $(CONFIG)/claude/notify.sh
CLAUDE_SETTINGS := $(HOME)/.claude/settings.json

claude:
	@echo "==> claude -> $(CLAUDE_NOTIFY)"
	$(call install_file,$(REPO)/claude/notify.sh,$(CLAUDE_NOTIFY))
	@chmod +x "$(CLAUDE_NOTIFY)"
	@if ! command -v jq >/dev/null 2>&1; then \
		echo "  WARNING: jq not found — cannot merge hooks into $(CLAUDE_SETTINGS)."; \
		echo "           Install it ('brew install jq') and re-run 'make claude'."; \
		exit 0; \
	fi
	@mkdir -p "$(HOME)/.claude"
	@[ -s "$(CLAUDE_SETTINGS)" ] || echo '{}' > "$(CLAUDE_SETTINGS)"
	@cp "$(CLAUDE_SETTINGS)" "$(CLAUDE_SETTINGS).bak"
	@jq --arg cmd "$(CLAUDE_NOTIFY)" 'def others(ev): (ev // []) | map(select(((.hooks // []) | map(.command // "") | join(" ")) | contains("claude/notify.sh") | not)); def entry: {hooks: [{type: "command", command: $$cmd, async: true}]}; .hooks.Notification = (others(.hooks.Notification) + [entry]) | .hooks.Stop = (others(.hooks.Stop) + [entry])' "$(CLAUDE_SETTINGS).bak" > "$(CLAUDE_SETTINGS)"
	@echo "  hooked Notification + Stop in $(CLAUDE_SETTINGS) (previous copy: .bak)"
	@echo "  note: a running Claude Code session picks these up on /hooks or restart"
