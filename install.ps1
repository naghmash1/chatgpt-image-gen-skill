# install.ps1 — install chatgpt-image-gen skill, imgnobg CLI, and the Playwright MCP block on Windows.
# Idempotent: re-running is safe; the MCP merge is a no-op if the playwright server is already configured.
# Run from PowerShell (NOT cmd):  .\install.ps1
#
# If you get "running scripts is disabled on this system", first run:
#   Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned

$ErrorActionPreference = 'Stop'

$repoDir       = Split-Path -Parent $MyInvocation.MyCommand.Path
$skillSrc      = Join-Path $repoDir 'skill\SKILL.md'
$imgnobgSrc    = Join-Path $repoDir 'bin\imgnobg'
$imgnobgCmdSrc = Join-Path $repoDir 'bin\imgnobg.cmd'

$skillDstDir  = Join-Path $env:USERPROFILE '.claude\skills\chatgpt-image-gen'
$binDstDir    = Join-Path $env:USERPROFILE '.local\bin'
$claudeConfig = Join-Path $env:USERPROFILE '.claude.json'
$mcpProfileDir = Join-Path $env:USERPROFILE '.config\playwright-mcp-chatgpt'
$mcpOutputDir  = Join-Path $env:USERPROFILE 'Pictures\chatgpt-images'

function Bold($msg) { Write-Host $msg -ForegroundColor White -BackgroundColor Black }
function Ok($msg)   { Write-Host "  [OK] $msg" -ForegroundColor Green }
function Warn($msg) { Write-Host "  [!]  $msg" -ForegroundColor Yellow }
function Err($msg)  { Write-Host "  [X]  $msg" -ForegroundColor Red }

# 1. Preflight
Bold "Preflight checks"
if (-not (Get-Command npx -ErrorAction SilentlyContinue)) {
    Err "node/npx not found. Install Node.js LTS from https://nodejs.org/ then re-run."
    exit 1
}
$pythonCmd = $null
if (Get-Command py     -ErrorAction SilentlyContinue) { $pythonCmd = 'py -3' }
elseif (Get-Command python -ErrorAction SilentlyContinue) { $pythonCmd = 'python' }
if (-not $pythonCmd) {
    Err "Python 3 not found. Install from https://www.python.org/downloads/ (check 'Add to PATH' during install)."
    exit 1
}
$chromeCandidates = @(
    (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'),
    (Join-Path $env:LOCALAPPDATA 'Google\Chrome\Application\chrome.exe')
)
$chromePath = $chromeCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $chromePath) {
    Warn "Google Chrome not detected in standard locations. Playwright MCP needs real Chrome (not Chromium). Install from https://www.google.com/chrome/ before first use."
} else {
    Ok "Chrome found at $chromePath"
}
Ok "npx, $pythonCmd present"

# 2. Install the skill
Bold "Installing skill -> $skillDstDir"
New-Item -ItemType Directory -Force -Path $skillDstDir | Out-Null
Copy-Item -Force $skillSrc (Join-Path $skillDstDir 'SKILL.md')
Ok "Copied SKILL.md"

# 3. Install imgnobg (script + Windows shim)
Bold "Installing imgnobg -> $binDstDir"
New-Item -ItemType Directory -Force -Path $binDstDir | Out-Null
Copy-Item -Force $imgnobgSrc    (Join-Path $binDstDir 'imgnobg')
Copy-Item -Force $imgnobgCmdSrc (Join-Path $binDstDir 'imgnobg.cmd')
Ok "Installed imgnobg + imgnobg.cmd shim"

# 4. PATH check
$pathParts = $env:PATH -split ';' | ForEach-Object { $_.TrimEnd('\') }
if ($pathParts -notcontains $binDstDir.TrimEnd('\')) {
    Warn "$binDstDir is NOT on your user PATH."
    Write-Host "      Add it permanently with:" -ForegroundColor Yellow
    Write-Host "        [Environment]::SetEnvironmentVariable('Path', `$env:Path + ';$binDstDir', 'User')" -ForegroundColor Yellow
    Write-Host "      Then restart your shell." -ForegroundColor Yellow
} else {
    Ok "$binDstDir is on PATH"
}

# 5. Python dep check
Bold "Checking imgnobg Python deps (rembg)"
$rembgCheck = & cmd /c "$pythonCmd -c `"import rembg`" 2>nul"
if ($LASTEXITCODE -eq 0) {
    Ok "rembg already installed"
} else {
    Warn "rembg not installed. Install with:"
    Write-Host "        $pythonCmd -m pip install `"rembg[cpu]`"" -ForegroundColor Yellow
}

# 6. MCP profile + output dirs
Bold "Creating Playwright MCP directories"
New-Item -ItemType Directory -Force -Path $mcpProfileDir | Out-Null
New-Item -ItemType Directory -Force -Path $mcpOutputDir  | Out-Null
Ok "Profile dir:  $mcpProfileDir"
Ok "Output dir:   $mcpOutputDir"

# 7. Merge MCP config into ~/.claude.json
Bold "Merging Playwright MCP block into $claudeConfig"
if (-not (Test-Path $claudeConfig)) {
    '{}' | Set-Content -Encoding UTF8 $claudeConfig
    Ok "Created empty $claudeConfig"
}

# Validate it's JSON before touching
try {
    $config = Get-Content -Raw $claudeConfig | ConvertFrom-Json
} catch {
    Err "$claudeConfig is not valid JSON. Fix it manually before re-running."
    exit 1
}

$backup = "$claudeConfig.bak.$(Get-Date -Format 'yyyyMMdd-HHmmss')"
Copy-Item -Force $claudeConfig $backup
Ok "Backed up existing config -> $backup"

$pwBlock = [PSCustomObject]@{
    command = 'npx'
    args = @(
        '-y',
        '@playwright/mcp@latest',
        '--browser', 'chrome',
        '--user-data-dir', $mcpProfileDir,
        '--output-dir',    $mcpOutputDir,
        '--caps',          'vision'
    )
}

# Ensure mcpServers exists (note: explicit parens — PowerShell's -not binds tighter than -contains)
if ((-not ($config.PSObject.Properties.Name -contains 'mcpServers')) -or ($null -eq $config.mcpServers)) {
    $config | Add-Member -Force -NotePropertyName 'mcpServers' -NotePropertyValue ([PSCustomObject]@{})
}

$existing = $config.mcpServers.PSObject.Properties.Name -contains 'playwright'
if ($existing) {
    $oldJson = $config.mcpServers.playwright | ConvertTo-Json -Depth 100 -Compress
    $newJson = $pwBlock | ConvertTo-Json -Depth 100 -Compress
    if ($oldJson -eq $newJson) {
        Ok "playwright MCP entry already matches - no changes needed"
    } else {
        Warn "playwright MCP entry already exists with different settings."
        Write-Host "      Current entry:" -ForegroundColor Yellow
        Write-Host ($config.mcpServers.playwright | ConvertTo-Json -Depth 100) -ForegroundColor Yellow
        Write-Host "      Proposed entry:" -ForegroundColor Yellow
        Write-Host ($pwBlock | ConvertTo-Json -Depth 100) -ForegroundColor Yellow
        $ans = Read-Host "  Overwrite the existing playwright entry? [y/N]"
        if ($ans -match '^[Yy]$') {
            $config.mcpServers.playwright = $pwBlock
            $config | ConvertTo-Json -Depth 100 | Set-Content -Encoding UTF8 $claudeConfig
            Ok "Updated playwright MCP entry"
        } else {
            Warn "Left existing entry as-is. Backup remains at $backup"
        }
    }
} else {
    $config.mcpServers | Add-Member -Force -NotePropertyName 'playwright' -NotePropertyValue $pwBlock
    $config | ConvertTo-Json -Depth 100 | Set-Content -Encoding UTF8 $claudeConfig
    Ok "Added playwright MCP entry"
}

# 8. Final instructions
Bold "Done. Next steps:"
@"
  1. Restart Claude Code so it picks up the new MCP server.
  2. First run: ask Claude to "open chatgpt.com" - a real Chrome window opens.
     Log in to your ChatGPT account in that window. Session persists for weeks.
  3. Then: "generate an image of ..." and the skill drives the rest.

  Files installed:
    skill        -> $skillDstDir\SKILL.md
    imgnobg      -> $binDstDir\imgnobg(.cmd)
    mcp profile  -> $mcpProfileDir
    mcp output   -> $mcpOutputDir
    config       -> $claudeConfig (backup: $backup)
"@ | Write-Host
