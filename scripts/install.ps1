# install.ps1 - one-time setup. Safe to re-run: skips anything already done.
param([switch]$SkipModels, [switch]$SkipDocs)
. "$PSScriptRoot\common.ps1"
$ProgressPreference = 'SilentlyContinue'   # makes Invoke-WebRequest much faster

function Step($t) { Write-Host "`n=== $t ===" -ForegroundColor Cyan }
function Ask($q) { (Read-Host "$q [y/N]") -match '^(y|yes)$' }

# 1. GPU + Vulkan
Step "1/8 Checking AMD GPU and Vulkan"
$gpu = Get-CimInstance Win32_VideoController | Where-Object Name -match 'Radeon'
if (-not $gpu) { Write-Warning "No AMD Radeon GPU found. The model will run on CPU only (slow)." }
else { Write-Host "GPU: $($gpu.Name)  driver $($gpu.DriverVersion)" }
$vk = Get-Command vulkaninfo -ErrorAction SilentlyContinue
if ($vk) {
    $sum = (cmd /c "vulkaninfo --summary 2>nul") -join "`n"
    if ($sum -match 'Radeon') { Write-Host "Vulkan sees the Radeon GPU - OK" -ForegroundColor Green }
    else { Write-Warning "Vulkan does not list the Radeon GPU. Update the AMD Adrenalin driver, then re-run." }
} else { Write-Warning "vulkaninfo not found. Install the latest AMD Adrenalin driver (it ships Vulkan)." }

# 2. Prerequisites
Step "2/8 Checking Git, Node.js, Python"
$need = @()
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { $need += 'Git.Git' }
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { $need += 'OpenJS.NodeJS.LTS' }
$py = $null
foreach ($c in 'py', 'python') {
    $cmd = Get-Command $c -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -notmatch 'WindowsApps') { $py = $cmd.Source; break }
}
if (-not $py) { $need += 'Python.Python.3.12' }
if ($need.Count) {
    Write-Host "Missing: $($need -join ', ')"
    if (Ask "Install them now with winget?") {
        foreach ($id in $need) { winget install --id $id -e --accept-package-agreements --silent }
        Write-Warning "Close this window and run install.bat again so the new PATH is picked up."
        exit 1
    } else { throw "Install the missing tools, then re-run install.bat." }
}
Write-Host "Python: $py"

# 3. llama.cpp Vulkan build
Step "3/8 Downloading llama.cpp (Vulkan build)"
& "$PSScriptRoot\get-llama.ps1"

# 4. Models
$cfg = Get-Config
$ram = Get-RamGB
$mainFile = Get-MainModelFile $cfg
Step "4/8 Models (RAM detected: $ram GB -> $mainFile)"
function Get-Model($repo, $file) {
    $dest = Join-Path $ModelDir $file
    if (Test-Path $dest) { Write-Host "Have $file"; return }
    $url = "https://huggingface.co/$repo/resolve/main/$file"
    Write-Host "Downloading $file ..."
    # curl.exe (built into Windows 10+) supports resume with -C -
    & curl.exe -L --fail -C - -o "$dest.part" $url
    if ($LASTEXITCODE -ne 0) { throw "Download failed: $url" }
    Move-Item "$dest.part" $dest -Force
}
if (-not $SkipModels) {
    $drive = (Get-Item $ModelDir).PSDrive
    $freeGB = [math]::Round((Get-PSDrive $drive.Name).Free / 1GB)
    Write-Host "Free space on $($drive.Name): $freeGB GB (need about 17 GB, or 25 GB with the 7B fast model)"
    Get-Model $cfg.main.repo $mainFile
    Get-Model $cfg.autocomplete.repo $cfg.autocomplete.file
    Get-Model $cfg.embed.repo $cfg.embed.file
    if (Ask "Also download the optional 7B fast model (4.7 GB)?") { Get-Model $cfg.fast.repo $cfg.fast.file }
}

# 5. Aider + git MCP server (Python)
Step "5/8 Installing Aider and the git MCP server"
& $py -m pip install --upgrade pip --quiet
& $py -m pip install --upgrade aider-chat mcp-server-git --quiet
if ($LASTEXITCODE -ne 0) { throw "pip install failed (aider-chat / mcp-server-git). Use Python 3.10-3.12." }
Set-Content (Join-Path $RunDir 'python.txt') $py

# 6. Node MCP servers (cached so they work offline later)
Step "6/8 Installing MCP servers (filesystem, Playwright, docs)"
# Global install also fills the npm cache, so 'npx --prefer-offline' works without internet.
# Playwright MCP uses Microsoft Edge (already on Windows), so no browser download is needed.
npm install -g @modelcontextprotocol/server-filesystem @playwright/mcp
Push-Location (Join-Path $Root 'mcp\docs-server'); npm install --omit=dev; Pop-Location

# 7. Offline docs
if (-not $SkipDocs) { Step "7/8 Downloading offline docs"; & "$PSScriptRoot\get-docs.ps1" }

# 8. VS Code + configs
Step "8/8 Continue extension and config files"
if (Get-Command code -ErrorAction SilentlyContinue) { code --install-extension Continue.continue --force }
else { Write-Warning "VS Code 'code' command not found. Install the Continue extension by hand." }
& "$PSScriptRoot\write-configs.ps1"

Write-Host "`nDone. Next: run benchmark.bat once (auto-tunes speed), then start.bat daily." -ForegroundColor Green
