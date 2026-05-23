# chatgpt-image-gen

A Claude Code skill that generates and edits images by driving **chatgpt.com** through a Playwright MCP server. Uses your logged-in ChatGPT Plus/Pro session — no API key, no per-image billing. Ships with `imgnobg`, a small CLI that strips backgrounds locally (rembg / U²Net / ISNet) for cases where you want transparent PNGs.

## Platform support

| Platform | Status |
|---|---|
| **Linux** | `install.sh` |
| **macOS** | `install.sh` |
| **Windows (WSL2)** | `install.sh` from inside WSL — easiest path |
| **Windows (native)** | `install.ps1` (PowerShell) |

## What you get

- **`chatgpt-image-gen` skill** — installed to `~/.claude/skills/chatgpt-image-gen/`. Teaches Claude how to drive ChatGPT to produce images, where to save them per-project, and the full prompt-writing playbook.
- **`imgnobg` CLI** — installed to `~/.local/bin/imgnobg`. Strips backgrounds locally; multiple model choices for illustrations / portraits / anime / logos.
- **Playwright MCP config** — added to `~/.claude.json` so Claude Code can drive a real Chrome window with your persistent ChatGPT session.

## Prerequisites

| Requirement | Why |
|---|---|
| **Claude Code** | The skill is invoked by Claude Code; nothing else uses it. Works on Linux, macOS, Windows (native or WSL). |
| **Google Chrome** (not Chromium) | Playwright MCP needs real Chrome to evade Cloudflare bot detection. |
| **Node.js** (LTS, with `npx`) | Runs the Playwright MCP server. |
| **Python 3** | For `imgnobg`. |
| **`jq`** | Used by `install.sh` to safely merge into `~/.claude.json`. Not needed on Windows — `install.ps1` uses built-in PowerShell JSON cmdlets instead. |
| **ChatGPT Plus or Pro account** | The whole point — image gen lives behind the paid tier. Free tier won't work. |

Install missing tools:

```bash
# Debian/Ubuntu
sudo apt install jq python3 python3-pip nodejs npm

# macOS
brew install jq node python3

# Windows (winget) — jq is optional, install.ps1 doesn't need it
winget install OpenJS.NodeJS.LTS Python.Python.3.12 Google.Chrome
```

## Install

### Linux / macOS

```bash
git clone https://github.com/naghmash1/chatgpt-image-gen-skill.git
cd chatgpt-image-gen-skill
./install.sh
```

Then install the Python dep for `imgnobg`:

```bash
pip install 'rembg[cpu]'
# or, isolated:
pipx install --include-deps 'rembg[cpu]'
```

### Windows

You have two options. **WSL2 is the easier path** if you're not already invested in native Windows tooling — Claude Code works great inside WSL and the Linux installer above just works.

#### Option A — WSL2 (recommended)

1. Install WSL2 + Ubuntu: `wsl --install` in an elevated PowerShell, reboot.
2. Open the Ubuntu shell, install prerequisites (`sudo apt install jq python3 python3-pip nodejs npm`).
3. Install Google Chrome inside WSL (real Chrome, not Chromium): see the [official .deb install steps](https://www.google.com/chrome/).
4. Clone this repo inside WSL and run `./install.sh`.
5. Use Claude Code from inside WSL (`claude` command in the Ubuntu shell).

#### Option B — Native Windows

```powershell
git clone https://github.com/naghmash1/chatgpt-image-gen-skill.git
cd chatgpt-image-gen-skill
.\install.ps1
```

If PowerShell rejects the script with "running scripts is disabled on this system," allow user-scope scripts once:

```powershell
Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
```

Then install the Python dep:

```powershell
py -3 -m pip install "rembg[cpu]"
```

**Native-Windows paths the installer uses** (everything is under your user profile):

| Purpose | Path |
|---|---|
| Skill | `%USERPROFILE%\.claude\skills\chatgpt-image-gen\SKILL.md` |
| `imgnobg` CLI | `%USERPROFILE%\.local\bin\imgnobg` + `imgnobg.cmd` shim |
| Chrome profile | `%USERPROFILE%\.config\playwright-mcp-chatgpt\` |
| Scratch output | `%USERPROFILE%\Pictures\chatgpt-images\` |
| Claude config | `%USERPROFILE%\.claude.json` (backed up before merge) |

The installer warns if `%USERPROFILE%\.local\bin` isn't on your `PATH` and shows the one-liner to add it permanently.

### What the installer does (any platform)

1. Copies the skill to `~/.claude/skills/chatgpt-image-gen/`.
2. Copies `imgnobg` to `~/.local/bin/` (+ `imgnobg.cmd` shim on Windows) and makes it executable.
3. Creates `~/.config/playwright-mcp-chatgpt/` (the persistent Chrome profile dir — initially empty, your login lives here later).
4. Creates `~/Pictures/chatgpt-images/` (default scratch output dir).
5. **Backs up `~/.claude.json`** to `~/.claude.json.bak.<timestamp>`, then merges in the Playwright MCP block. If a `playwright` MCP entry already exists with different settings, the installer asks before overwriting.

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
| `imgnobg: missing dependency` | `pip install 'rembg[cpu]'` (Linux/macOS) or `py -3 -m pip install "rembg[cpu]"` (Windows) |
| `imgnobg` not found after install | Linux/macOS: add `~/.local/bin` to `PATH`. Windows: add `%USERPROFILE%\.local\bin` to `PATH` (installer prints the exact command). |
| Windows: `install.ps1: running scripts is disabled` | Run once: `Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned` |

## Uninstall

### Linux / macOS

```bash
rm -rf ~/.claude/skills/chatgpt-image-gen
rm -f ~/.local/bin/imgnobg
jq 'del(.mcpServers.playwright)' ~/.claude.json > ~/.claude.json.tmp && mv ~/.claude.json.tmp ~/.claude.json
# Optionally also wipe the persistent Chrome profile (this logs you out):
rm -rf ~/.config/playwright-mcp-chatgpt
```

### Windows (PowerShell)

```powershell
Remove-Item -Recurse -Force "$env:USERPROFILE\.claude\skills\chatgpt-image-gen"
Remove-Item -Force "$env:USERPROFILE\.local\bin\imgnobg","$env:USERPROFILE\.local\bin\imgnobg.cmd" -ErrorAction SilentlyContinue
$cfg = "$env:USERPROFILE\.claude.json"
$j = Get-Content -Raw $cfg | ConvertFrom-Json
$j.mcpServers.PSObject.Properties.Remove('playwright')
$j | ConvertTo-Json -Depth 100 | Set-Content -Encoding UTF8 $cfg
# Optionally also wipe the persistent Chrome profile (logs you out of ChatGPT):
Remove-Item -Recurse -Force "$env:USERPROFILE\.config\playwright-mcp-chatgpt"
```

## Credits

- Background-removal models via [`rembg`](https://github.com/danielgatis/rembg).
- The Playwright MCP server: [`@playwright/mcp`](https://github.com/microsoft/playwright-mcp).
- For landing-page / multi-section image direction, the skill knows how to attach Leon Lin's [`imagegen-frontend-web`](https://github.com/Leonxlnx/taste-skill) skill file to a ChatGPT conversation when needed.

## License

MIT. See `LICENSE`.
