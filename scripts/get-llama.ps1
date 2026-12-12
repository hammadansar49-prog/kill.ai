# Downloads the latest llama.cpp Windows Vulkan build into bin\llama (keeps the old one as bin\llama.old)
. "$PSScriptRoot\common.ps1"
$ProgressPreference = 'SilentlyContinue'
# 'latest' is not always a build release, so take the newest release that has a Windows Vulkan zip
$releases = Invoke-RestMethod 'https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=15' -Headers @{ 'User-Agent' = 'LocalAI-installer' }
$rel = $null; $asset = $null
foreach ($r in $releases) {
    $asset = $r.assets | Where-Object name -match 'bin-win-vulkan-x64\.zip$' | Select-Object -First 1
    if ($asset) { $rel = $r; break }
}
if (-not $asset) { throw "No Windows Vulkan build found in the last 15 llama.cpp releases." }

$verFile = Join-Path $BinDir 'VERSION.txt'
if ((Test-Path $verFile) -and ((Get-Content $verFile) -eq $rel.tag_name)) { Write-Host "llama.cpp $($rel.tag_name) already installed"; return }

$tmp = Join-Path $env:TEMP $asset.name
Write-Host "Downloading $($asset.name) ($([math]::Round($asset.size/1MB)) MB)"
Invoke-WebRequest $asset.browser_download_url -OutFile $tmp
$new = "$BinDir.new"
if (Test-Path $new) { Remove-Item $new -Recurse -Force }
Expand-Archive $tmp $new
# some releases nest files in a subfolder
$exe = Get-ChildItem $new -Recurse -Filter 'llama-server.exe' | Select-Object -First 1
if (-not $exe) { throw "llama-server.exe missing from the archive." }
if (Test-Path $BinDir) {
    if (Test-Path "$BinDir.old") { Remove-Item "$BinDir.old" -Recurse -Force }
    Move-Item $BinDir "$BinDir.old"
}
Move-Item $exe.DirectoryName $BinDir
if (Test-Path $new) { Remove-Item $new -Recurse -Force }
Set-Content $verFile $rel.tag_name
Remove-Item $tmp -Force

Write-Host "Installed llama.cpp $($rel.tag_name). Vulkan devices:"
& (Join-Path $BinDir 'llama-server.exe') --list-devices
