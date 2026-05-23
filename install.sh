#!/usr/bin/env bash
# install.sh — install chatgpt-image-gen skill, imgnobg CLI, and the Playwright MCP block.
# Idempotent: re-running is safe; the MCP merge is a no-op if the playwright server is already configured.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_SRC="$REPO_DIR/skill/SKILL.md"
IMGNOBG_SRC="$REPO_DIR/bin/imgnobg"

SKILL_DST_DIR="$HOME/.claude/skills/chatgpt-image-gen"
BIN_DST_DIR="$HOME/.local/bin"
CLAUDE_CONFIG="$HOME/.claude.json"
MCP_PROFILE_DIR="$HOME/.config/playwright-mcp-chatgpt"
MCP_OUTPUT_DIR="$HOME/Pictures/chatgpt-images"

bold() { printf "\033[1m%s\033[0m\n" "$*"; }
ok()   { printf "  \033[32m✓\033[0m %s\n" "$*"; }
warn() { printf "  \033[33m!\033[0m %s\n" "$*"; }
err()  { printf "  \033[31m✗\033[0m %s\n" "$*" >&2; }

# 1. Preflight
bold "Preflight checks"
command -v jq    >/dev/null 2>&1 || { err "jq not found — install with: sudo apt install jq  (or: brew install jq)"; exit 1; }
command -v node  >/dev/null 2>&1 || { err "node/npx not found — install Node.js (LTS) first"; exit 1; }
command -v python3 >/dev/null 2>&1 || { err "python3 not found"; exit 1; }
command -v google-chrome >/dev/null 2>&1 || command -v chrome >/dev/null 2>&1 || \
  warn "Google Chrome not found on PATH — Playwright MCP needs real Chrome (not Chromium). Install before first use."
ok "jq, node, python3 present"

# 2. Install the skill
bold "Installing skill → $SKILL_DST_DIR"
mkdir -p "$SKILL_DST_DIR"
cp "$SKILL_SRC" "$SKILL_DST_DIR/SKILL.md"
ok "Copied SKILL.md"

# 3. Install imgnobg
bold "Installing imgnobg → $BIN_DST_DIR/imgnobg"
mkdir -p "$BIN_DST_DIR"
cp "$IMGNOBG_SRC" "$BIN_DST_DIR/imgnobg"
chmod +x "$BIN_DST_DIR/imgnobg"
ok "Installed imgnobg CLI"
case ":$PATH:" in
  *":$BIN_DST_DIR:"*) ok "$BIN_DST_DIR is on PATH" ;;
  *) warn "$BIN_DST_DIR is NOT on PATH. Add to your shell rc:  export PATH=\"\$HOME/.local/bin:\$PATH\"" ;;
esac

# 4. Python dependency for imgnobg
bold "Checking imgnobg Python deps (rembg)"
if python3 -c "import rembg" 2>/dev/null; then
  ok "rembg already installed"
else
  warn "rembg not installed. Install with one of:"
  echo "      pip install 'rembg[cpu]'"
  echo "      pipx install --include-deps 'rembg[cpu]'"
  echo "      (or use a venv)"
fi

# 5. MCP profile + output dirs
bold "Creating Playwright MCP directories"
mkdir -p "$MCP_PROFILE_DIR" "$MCP_OUTPUT_DIR"
ok "Profile dir:  $MCP_PROFILE_DIR"
ok "Output dir:   $MCP_OUTPUT_DIR"

# 6. Merge MCP config into ~/.claude.json
bold "Merging Playwright MCP block into $CLAUDE_CONFIG"
if [ ! -f "$CLAUDE_CONFIG" ]; then
  echo "{}" > "$CLAUDE_CONFIG"
  ok "Created empty $CLAUDE_CONFIG"
fi

# Validate the file is JSON; bail loudly if not (don't clobber)
if ! jq empty "$CLAUDE_CONFIG" >/dev/null 2>&1; then
  err "$CLAUDE_CONFIG is not valid JSON. Fix it manually before re-running."
  exit 1
fi

# Back up before mutating
BACKUP="$CLAUDE_CONFIG.bak.$(date +%Y%m%d-%H%M%S)"
cp "$CLAUDE_CONFIG" "$BACKUP"
ok "Backed up existing config → $BACKUP"

# Build the playwright entry with the user's actual $HOME expanded
PLAYWRIGHT_BLOCK=$(jq -n \
  --arg profile "$MCP_PROFILE_DIR" \
  --arg output  "$MCP_OUTPUT_DIR" \
  '{
    command: "npx",
    args: ["-y","@playwright/mcp@latest","--browser","chrome","--user-data-dir",$profile,"--output-dir",$output,"--caps","vision"]
  }')

# Detect existing entry
if jq -e '.mcpServers.playwright' "$CLAUDE_CONFIG" >/dev/null 2>&1; then
  EXISTING=$(jq '.mcpServers.playwright' "$CLAUDE_CONFIG")
  if [ "$(echo "$EXISTING" | jq -S .)" = "$(echo "$PLAYWRIGHT_BLOCK" | jq -S .)" ]; then
    ok "playwright MCP entry already matches — no changes needed"
  else
    warn "playwright MCP entry already exists with different settings."
    echo "      Current entry:"
    echo "$EXISTING" | sed 's/^/        /'
    echo "      Proposed entry:"
    echo "$PLAYWRIGHT_BLOCK" | sed 's/^/        /'
    read -r -p "  Overwrite the existing playwright entry? [y/N] " ANS
    if [ "${ANS:-N}" = "y" ] || [ "${ANS:-N}" = "Y" ]; then
      jq --argjson pw "$PLAYWRIGHT_BLOCK" '.mcpServers.playwright = $pw' "$CLAUDE_CONFIG" > "$CLAUDE_CONFIG.tmp" && mv "$CLAUDE_CONFIG.tmp" "$CLAUDE_CONFIG"
      ok "Updated playwright MCP entry"
    else
      warn "Left existing entry as-is. Backup remains at $BACKUP"
    fi
  fi
else
  jq --argjson pw "$PLAYWRIGHT_BLOCK" '.mcpServers = ((.mcpServers // {}) + {playwright: $pw})' "$CLAUDE_CONFIG" > "$CLAUDE_CONFIG.tmp" && mv "$CLAUDE_CONFIG.tmp" "$CLAUDE_CONFIG"
  ok "Added playwright MCP entry"
fi

# 7. Final instructions
bold "Done. Next steps:"
cat <<EOF
  1. Restart Claude Code so it picks up the new MCP server.
  2. First run: ask Claude to "open chatgpt.com" — a real Chrome window opens.
     Log in to your ChatGPT account in that window. Session persists for weeks.
  3. Then: "generate an image of …" and the skill drives the rest.

  Files installed:
    skill        → $SKILL_DST_DIR/SKILL.md
    imgnobg      → $BIN_DST_DIR/imgnobg
    mcp profile  → $MCP_PROFILE_DIR
    mcp output   → $MCP_OUTPUT_DIR
    config       → $CLAUDE_CONFIG (backup: $BACKUP)
EOF
