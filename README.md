# chatgpt-image-gen

A Claude Code skill that generates and edits images by driving **chatgpt.com** through a Playwright MCP server. Uses your logged-in ChatGPT Plus/Pro session — no API key, no per-image billing. Ships with `imgnobg`, a small CLI that strips backgrounds locally (rembg / U²Net / ISNet) for cases where you want transparent PNGs.

## What you get

- **`chatgpt-image-gen` skill** — installed to `~/.claude/skills/chatgpt-image-gen/`. Teaches Claude how to drive ChatGPT to produce images, where to save them per-project, and the full prompt-writing playbook.
- **`imgnobg` CLI** — installed to `~/.local/bin/imgnobg`. Strips backgrounds locally; multiple model choices for illustrations / portraits / anime / logos.
- **Playwright MCP config** — added to `~/.claude.json` so Claude Code can drive a real Chrome window with your persistent ChatGPT session.

## Prerequisites

| Requirement | Why |
|---|---|
| **Claude Code** | The skill is invoked by Claude Code; nothing else uses it. |
| **Google Chrome** (not Chromium) | Playwright MCP needs real Chrome to evade Cloudflare bot detection. |
| **Node.js** (LTS, with `npx`) | Runs the Playwright MCP server. |
| **Python 3** | For `imgnobg`. |
| **`jq`** | The installer uses it to safely merge into `~/.claude.json`. |
| **ChatGPT Plus or Pro account** | The whole point — image gen lives behind the paid tier. Free tier won't work. |

Install missing tools:

```bash
# Debian/Ubuntu
sudo apt install jq python3 nodejs npm

# macOS
brew install jq node python3
```

## Install

```bash
git clone https://github.com/<you>/chatgpt-image-gen-skill.git
cd chatgpt-image-gen-skill
./install.sh
```

The installer:
1. Copies the skill to `~/.claude/skills/chatgpt-image-gen/`.
2. Copies `imgnobg` to `~/.local/bin/` and `chmod +x`s it.
3. Creates `~/.config/playwright-mcp-chatgpt/` (the persistent Chrome profile dir — initially empty, your login lives here later).
4. Creates `~/Pictures/chatgpt-images/` (default scratch output dir).
5. **Backs up `~/.claude.json`** to `~/.claude.json.bak.<timestamp>`, then `jq`-merges in the Playwright MCP block. If a `playwright` MCP entry already exists with different settings, the installer asks before overwriting.

Then install the Python dep for `imgnobg`:

```bash
pip install 'rembg[cpu]'
# or, isolated:
pipx install --include-deps 'rembg[cpu]'
```

## First-time login

The skill needs to be able to load chatgpt.com while already authenticated. The first time you use it:

1. Restart Claude Code so it picks up the new MCP server.
2. Ask Claude: *"open chatgpt.com"*. A real Chrome window opens.
3. **You** log in to your ChatGPT account in that window (Claude will not try to log in for you — it'll wait).
4. Tell Claude you're back. Done. The login persists in `~/.config/playwright-mcp-chatgpt/` for weeks.

## Daily use

Just ask Claude for an image:

> generate a hero image of a stormy lighthouse, dramatic dusk lighting, wide cinematic 16:9, no humans

Claude will (per the skill instructions):
1. Drive ChatGPT to generate the image.
2. Fetch the original PNG (not the downscaled thumbnail).
3. Save it to a project-appropriate path (e.g. `./public/images/` in a Next.js repo) or to `~/Pictures/chatgpt-images/` if you're not in a project.
4. Show you the saved path and offer to drop in the markup (`<img>`, `<Image>`, markdown, etc.).

For transparent assets, mention *"no background"* / *"transparent"* / *"for overlay"* / *"as an icon"* — the skill triggers `imgnobg` automatically after generation.

## Configuration & customization

- **Skill content**: edit `~/.claude/skills/chatgpt-image-gen/SKILL.md`. Claude reads it fresh each session.
- **MCP entry**: in `~/.claude.json` under `mcpServers.playwright`. Change `--output-dir` to retarget where scratch images land; change `--user-data-dir` to swap which Chrome profile gets used.
- **`imgnobg` models**: see `imgnobg --help` for the full model list. First use of a non-default model downloads its ONNX file (~100–400 MB) into `~/.u2net/`.

## What this skill **does not** do

- **Does not store any credentials in the repo.** Login lives in Chrome's profile dir on your machine.
- **Does not consume ChatGPT API quota.** It uses the chat web UI through the browser, so it counts against your Plus/Pro chat limit (~40 images per 3 hours on Plus, much higher on Pro).
- **Does not handle simple edits** (resize, crop, format convert). Use Pillow / ImageMagick directly for those.

## Troubleshooting

| Symptom | Fix |
|---|---|
| Claude says the playwright tools aren't visible | Restart Claude Code. If still missing, check `~/.claude.json` has the `playwright` entry under `mcpServers`. |
| Chrome window shows the chatgpt.com login screen | Log in manually in that window. Tell Claude you're back. |
| Cloudflare challenge stays on screen | Wait ~5s, retry. If it persists, solve it manually in the visible window. |
| "Rate limit" notice in the chat | You've hit your Plus/Pro image-gen cap. Wait or upgrade. |
| `imgnobg: missing dependency` | `pip install 'rembg[cpu]'` |
| `imgnobg` not found after install | Add `~/.local/bin` to your `PATH`. |

## Uninstall

```bash
rm -rf ~/.claude/skills/chatgpt-image-gen
rm -f ~/.local/bin/imgnobg
jq 'del(.mcpServers.playwright)' ~/.claude.json > ~/.claude.json.tmp && mv ~/.claude.json.tmp ~/.claude.json
# Optionally also wipe the persistent Chrome profile (this logs you out):
rm -rf ~/.config/playwright-mcp-chatgpt
```

## Credits

- Background-removal models via [`rembg`](https://github.com/danielgatis/rembg).
- The Playwright MCP server: [`@playwright/mcp`](https://github.com/microsoft/playwright-mcp).
- For landing-page / multi-section image direction, the skill knows how to attach Leon Lin's [`imagegen-frontend-web`](https://github.com/Leonxlnx/taste-skill) skill file to a ChatGPT conversation when needed.

## License

MIT. See `LICENSE`.
