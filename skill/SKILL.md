---
name: chatgpt-image-gen
description: Generate or edit images by driving chatgpt.com through the Playwright MCP server. Use when the user asks for AI-generated artwork, illustrations, hero images, mockups, photo edits, or any task that needs an image produced from a text prompt. The MCP server uses the user's logged-in ChatGPT session (Plus/Pro subscription) — no API key, no per-image billing.
---

# chatgpt-image-gen

Drive chatgpt.com through Playwright MCP to generate images using the user's ChatGPT subscription. The Playwright MCP server is preconfigured in `~/.claude.json` with:
- `--browser chrome` (real Google Chrome, NOT bundled Chromium)
- Headed mode (visible window — required to evade Cloudflare bot detection)
- Persistent profile at `~/.config/playwright-mcp-chatgpt/`
- Downloads saved to `~/Pictures/chatgpt-images/`

## Tools available via the MCP server

This skill assumes the `playwright` MCP server is enabled in this session. Look for tool names like:
- `mcp__playwright__browser_navigate`
- `mcp__playwright__browser_snapshot` (returns an accessibility tree — preferred over screenshots for finding elements)
- `mcp__playwright__browser_click` / `browser_type` / `browser_press_key`
- `mcp__playwright__browser_wait_for`
- `mcp__playwright__browser_take_screenshot` (uses vision capability)
- `mcp__playwright__browser_close`

If those tools are not visible to the agent in this session, the MCP server isn't running — tell the user to restart Claude Code.

## First-time setup (only needed once, or after session expiry)

The persistent Chrome profile must already be logged into chatgpt.com. If you see the chatgpt.com login screen during a generation attempt:

1. Stop. Don't try to drive the login yourself.
2. Tell the user: *"Your ChatGPT session has expired. I'll open the browser; please log in and tell me when you're back."*
3. Navigate to https://chatgpt.com/ via `browser_navigate`.
4. Take a snapshot so the user sees what's on screen.
5. Wait for the user to confirm login is complete.
6. Resume the generation flow.

The login persists for weeks in the profile dir, so this is rare.

## Generation flow (per image)

1. **Navigate**: `browser_navigate("https://chatgpt.com/")`. The model selector in the header doesn't need to be touched — typing a prompt that starts with "Create an image" auto-routes to image gen.
2. **Snapshot the page** to find the composer textbox (accessible name *"Chat with ChatGPT"*).
3. **Type the prompt** with `browser_type` (use `submit: true` to press Enter inline). Prefer fuller prompts you craft yourself over the user's literal one — see prompt guidance below.
4. **Wait** with `browser_wait_for(time: 25)` and then snapshot. ChatGPT image gen typically takes 15–40s. Look for an `<img>` with alt text like *"Generated image: ..."*.
5. **Fetch the original** via `browser_evaluate` — this is the ONLY correct path. Do NOT use `browser_take_screenshot` to capture the image; that returns a downscaled rendered thumbnail (~480×480) with UI chrome (Edit button) baked in, not the real PNG.

   Use this evaluator (it runs inside the page so cookies are included, returns base64):
   ```js
   async () => {
     const img = Array.from(document.querySelectorAll('img'))
       .find(i => i.alt && i.alt.includes('Generated image'));
     if (!img) return { error: 'no image found' };
     const resp = await fetch(img.src, { credentials: 'include' });
     if (!resp.ok) return { error: `fetch failed: ${resp.status}` };
     const buf = new Uint8Array(await (await resp.blob()).arrayBuffer());
     let bin = ''; for (let i = 0; i < buf.length; i++) bin += String.fromCharCode(buf[i]);
     return { contentType: resp.headers.get('content-type'), size: buf.length, base64: btoa(bin) };
   }
   ```
   Pass `filename: "result.json"` to `browser_evaluate` so the base64 blob doesn't bloat tool output.

6. **Decode and save** — pick the destination based on context (see "Where to save" below), then decode via a short Python snippet in Bash:
   ```python
   import json, base64, os
   d = json.load(open(os.path.expanduser('~/result.json')))
   open(out_path, 'wb').write(base64.b64decode(d['base64']))
   ```
   Note: `browser_evaluate`'s `filename` lands in `$HOME`, not `--output-dir`. Delete the json after decoding.

7. **Print the saved path** so the user can pick up the file, and display the image inline via the `Read` tool so they can see the result without leaving the chat.

## Where to save (project vs. scratch)

Before writing the PNG, decide on the destination based on the current working directory:

1. **Inside a project** (cwd contains `package.json`, `index.html`, `astro.config.*`, `next.config.*`, `vite.config.*`, `pubspec.yaml`, etc., OR there's a `.git/` somewhere up the tree and it's not the user's home), save the image *into the project*:
   - **Next.js / React Router 7 / Remix** → `./public/images/` (referenced as `/images/foo.png`)
   - **Astro** → `./src/assets/images/` if optimized through `<Image>`, else `./public/images/`
   - **Vite + plain SPA** → `./public/images/` (or `./src/assets/` if the user imports them as modules)
   - **SvelteKit** → `./static/images/`
   - **Plain static site (HTML/CSS only)** → `./images/` or `./assets/images/` (use whichever already exists; otherwise create `./images/`)
   - **Generic/unknown** → `./assets/images/` and create the folder
   - If the project already has a clear images convention (look around once before committing to a path), follow it. Don't invent a new folder when an `images/` dir already lives somewhere.
   - File naming: `<short-slug>.png` for primary assets the user will reference (e.g. `hero-mountains.png`, `logo-fox.png`). Add `-nobg` suffix when transparent. Skip the timestamp prefix inside projects — they're noise in a tracked folder.

2. **Not in a project** (cwd is `~`, `/tmp`, scratch dir, etc.), save to `~/Pictures/chatgpt-images/<YYYYMMDD-HHMMSS>-<slug>.png`. Timestamp prefix here because this folder accumulates exploratory work.

3. **User explicitly specified a path** (e.g. *"save to ./hero.png"* or *"put it in src/img/"*) → always honor that exactly, overriding the heuristic.

**After saving**, also surface the path the user's code should reference (which differs from the disk path for some frameworks — e.g. Next.js stores at `./public/images/foo.png` but references it as `/images/foo.png`).

**Embedding markup**: if the user is mid-edit on a component / template / HTML file, offer to drop the appropriate markup directly:
- HTML: `<img src="..." alt="...">`
- React/JSX: `<img src="..." alt="..." />` or framework-native (`<Image>` in Next.js, `<Image>` in Astro)
- Markdown: `![alt](path)`
- CSS background: `background-image: url('...')`

## Always generate one image per ChatGPT turn

When the user asks for multiple images, send them as separate prompts — one image per turn. Do **not** ask for "N images in this response" or "generate 5 separate images" in a single message.

Observed behavior: when prompted for multiple images at once, ChatGPT typically collapses the request into a single composite frame (e.g. five small mockups side-by-side in one PNG) rather than producing N separate `<img>` elements. The composite is not what we want — each image needs to be its own file at its own aspect ratio so we can place it in the right slot.

If the user wants N images, structure it as N successive prompts in the same conversation:

1. First message: full art-direction context + spec for image 1.
2. Wait, fetch, save image 1.
3. Next message: short reference to the established style + spec for image 2 ("Now generate another image, same palette and style as above, but: …"). Reusing the chat keeps style consistency without re-pasting the whole brief.
4. Repeat for each image.

This is slower than a single batch round-trip but it's the only reliable way to get N distinct files. Don't try to chain "create the second image too" instructions inside one message — ChatGPT will either collapse them or only produce one.

## Known quirks

- **Output paths**: `browser_take_screenshot` and `browser_evaluate` with bare filenames write to `$HOME` (the MCP server's cwd), NOT to the configured `--output-dir`. Always pass absolute paths under `~/Pictures/chatgpt-images/`, or move the file after.
- **Refs change between snapshots**: don't reuse a `ref=eXXX` from an earlier snapshot; re-snapshot before each action. The `target` field for tools should be the bare ref like `e586`, not the full `textbox "Foo" [ref=e586]` syntax — that gets parsed as CSS and errors.
- **Image refs are buttons, not imgs**: in the accessibility tree, generated images appear as `button "Generated image: ..."` containing the `img`. The `<img>` natural dimensions are 1024–1280px square; the button renders it at ~480px.

## Transparent backgrounds (website assets, icons, isolated subjects)

ChatGPT's web UI will not reliably produce a transparent background even when asked. Don't trust prompt-side requests for transparency. Instead, generate normally, then strip the background locally with the `imgnobg` CLI (uses `rembg` / U²Net / ISNet, runs offline after first model download).

**Trigger this when** the user says: *"no background"*, *"transparent"*, *"PNG with alpha"*, *"for website"*, *"for overlay"*, *"as an icon"*, *"isolated"*, or when the use case clearly needs alpha (logos, mascots, hero spot illustrations, product cutouts).

**Usage**:
```bash
imgnobg ~/Pictures/chatgpt-images/<file>.png
# saves <file>-nobg.png next to the original

imgnobg input.png -m isnet-general-use        # crisper for illustrations
imgnobg input.png -m u2net_human_seg          # human subjects
imgnobg input.png -m isnet-anime              # cartoon / line-art / anime
imgnobg input.png --alpha-matting             # slower, smoother edges
```

**Model picking heuristic**:
- Logos, products, mixed scenes → default `u2net` (already downloaded).
- Illustrations, isometric scenes, painted styles → `isnet-general-use` (cleaner edges).
- Anime / cartoon / line-art / chibi → `isnet-anime`.
- Portraits with hair detail → `birefnet-portrait` with `--alpha-matting`.
- Each non-default model downloads its own ONNX file on first use (~100–400 MB), then caches in `~/.u2net/`.

**Subject-prompt tip**: even though we're stripping bg ourselves, write the prompt with **a contrasting, simple backdrop** (e.g. *"on a flat off-white studio backdrop"* or *"on a solid neutral gray background"*) — segmentation works much better when the subject is clearly separated from a plain field than when the model paints a busy scene behind it. ChatGPT's default tendency to add atmospheric backgrounds is what trips rembg up.

**Always keep both files**: save the original (`<name>.png`) AND the no-bg version (`<name>-nobg.png`). Sometimes the user wants the original after all; rerunning the generation costs a quota slot.

## Using Leon's imagegen-frontend-web skill for site/landing images

When the user asks for **website mockups, landing pages, marketing sites, product comps, hero/section/CTA design references**, or any image that's going to be used as a coding reference for a frontend build, attach Leon Lin's `imagegen-frontend-web.md` to the ChatGPT composer as a file attachment before issuing the generation prompt. The skill enforces composition variety, hero scale variation, background mode discipline, color palette consistency across a series, and the "one image per section" rule that batched landing-page mocks need.

The skill lives locally at `~/.claude/skills/imagegen-frontend-web/SKILL.md` (installed from https://github.com/Leonxlnx/taste-skill).

### File attachment workflow (preferred)

Manually you'd just Ctrl+C the SKILL.md file in your file manager and Ctrl+V into the ChatGPT composer — it auto-attaches as a file. Via Playwright MCP, the equivalent is the file picker. Two important details:

1. **Pre-stage the file in an MCP-allowed root.** The `browser_file_upload` tool only accepts paths under the MCP server's configured roots — typically `~/Pictures/chatgpt-images/` and the user's project. The skill file under `~/.claude/skills/` is **not** an allowed root, so you must copy it first:

   ```bash
   cp ~/.claude/skills/imagegen-frontend-web/SKILL.md ~/Pictures/chatgpt-images/imagegen-frontend-web.md
   ```

2. **Click → click → upload flow.**
   - Click the `Add files and more` button (`[data-testid="composer-plus-btn"]`, `aria-label="Add files and more"`).
   - In the menu that opens, click `Add photos & files` (`role=menuitem`, name `/Add photos & files/`).
   - The OS file chooser opens, which Playwright surfaces via `browser_file_upload`. Pass the staged path under `~/Pictures/chatgpt-images/`.
   - The composer now shows a pill `group "imagegen-frontend-web.md"` — that's confirmation the attach worked.

3. **Send the actual brief in the SAME submission.** Type the image prompt into the composer with the file still attached, optionally starting with *"Use the attached imagegen-frontend-web skill for this image."* The skill arrives with the brief as one user turn, so ChatGPT reads it as context. No separate "acknowledge first" round-trip needed.

4. **For subsequent prompts in the same chat**, the skill is already in conversation context — you don't need to re-attach it. Just reference it: *"Use the same skill as above."*

Do **not** use Leon's skill for: standalone illustrations, isolated subjects, mascots/logos, single mood/cover images that aren't structured as a site section. It's overkill and may pull the output toward layout-style results when you wanted art-style results.

A mobile companion exists at `skills/imagegen-frontend-mobile` in the same repo — download on demand if the user asks for app screen / mobile-first comps.

## Prompt-writing guidance

ChatGPT's image gen (gpt-image-1 under the hood) responds well to:
- **Subject + setting + style + lighting + framing** in one sentence
- Explicit composition cues: *"wide cinematic 16:9 composition"*, *"square album-cover framing"*, *"portrait orientation"*
- Negative steering inline: *"no text, no watermarks, no humans in frame"*
- For edits: upload the reference (drag-drop into composer is the easy path — but with MCP you may need to use `browser_file_upload`). Describe the change, not the whole image.

When the user gives a vague request, write a richer prompt yourself, then show them the prompt you used alongside the image so they can iterate.

## Reporting back to the user

After each successful generation:
1. The saved file path (and embed/show the image if the surface supports it).
2. The exact prompt you sent to ChatGPT (especially if you elaborated).
3. Iteration prompts: *"more X, less Y, different framing, want me to feed in a reference image?"*

## Post-run cleanup

The MCP server auto-writes a `.yml` accessibility snapshot and a `.log` console capture to `--output-dir` (default `~/Pictures/chatgpt-images/`) for every `browser_navigate` / `browser_snapshot` / `browser_evaluate` call. These accumulate fast — a single image-gen session can leave 30+ files behind. They're disposable: nothing in the skill or the MCP reads them back.

At the end of an image-generation session (after the user confirms the work is done, before commit/push), run:

```bash
find ~/Pictures/chatgpt-images/ -maxdepth 1 \( -name 'page-*.yml' -o -name 'console-*.log' \) -delete
```

Keep:
- Any `.png` / `.jpg` results you intentionally saved here (rare — we usually save into the project or `/tmp`).
- Any `.md` files you staged for file-attachment uploads (e.g. `imagegen-frontend-web.md`) — these get reused.

Don't `rm -rf` the whole folder — the MCP profile config doesn't live here, but the directory itself needs to exist for the MCP server.

## Failure modes

- **Login intercept** → ask user to log in (see first-time setup section).
- **Cloudflare challenge page** → almost always passes on its own after a moment; wait 5s and re-snapshot. If it persists, ask user to solve the challenge in the visible window.
- **Rate limit notice** ("You've reached your limit on image generations") → tell user. Plus has caps around ~40 per 3-hour window, Pro is much higher.
- **Image moderation refusal** → ChatGPT refused the prompt. Rewrite to be less ambiguous or less near a sensitive topic, retry.
- **Stale selectors / unexpected DOM** → take a snapshot, share what you see with the user, ask for guidance. UI rot is the main maintenance burden of this approach.

## Don't

- Don't use `browser_take_screenshot` to "save" the generated image — it captures the rendered thumbnail with UI chrome, not the original PNG. Use the in-page fetch (step 5) every time.
- Don't try this for simple image edits Pillow/ImageMagick can do locally (resize, crop, format convert).
- Don't silently retry on a refusal — surface it.
- Don't close the browser between generations in the same session — reuse the tab.
- Don't use this on a project's `.mcp.json` scope; it's user-scope only.
