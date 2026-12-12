# Downloads framework docs (markdown only) into docs\<name> for offline search.
# Set "ref" in configs\docs-sources.json to a tag (e.g. "v15.5.0") to match your project's version.
. "$PSScriptRoot\common.ps1"
$DocsDir = Join-Path $Root 'docs'
if (-not (Test-Path $DocsDir)) { New-Item -ItemType Directory $DocsDir | Out-Null }
$sources = Get-Content (Join-Path $Root 'configs\docs-sources.json') -Raw | ConvertFrom-Json
$tmpRoot = Join-Path $env:TEMP 'localai-docs'

foreach ($s in $sources) {
    Write-Host "Docs: $($s.name) ..." -NoNewline
    $tmp = Join-Path $tmpRoot $s.name
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    $branch = @(); if ($s.ref) { $branch = @('--branch', $s.ref) }
    git clone --quiet --depth 1 --filter=blob:none --sparse @branch $s.repo $tmp
    if ($LASTEXITCODE -ne 0) { Write-Host " clone failed" -ForegroundColor Yellow; continue }
    git -C $tmp sparse-checkout set $s.path
    $src = Join-Path $tmp $s.path
    if (-not (Test-Path $src)) { Write-Host " path '$($s.path)' not found (repo layout changed?)" -ForegroundColor Yellow; continue }
    $dest = Join-Path $DocsDir $s.name
    if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
    $files = Get-ChildItem $src -Recurse -File -Include *.md, *.mdx
    foreach ($f in $files) {
        $rel = $f.FullName.Substring($src.Length).TrimStart('\')
        $out = Join-Path $dest $rel
        New-Item -ItemType Directory (Split-Path $out) -Force | Out-Null
        Copy-Item $f.FullName $out
    }
    Write-Host " $($files.Count) files" -ForegroundColor Green
}
if (Test-Path $tmpRoot) { Remove-Item $tmpRoot -Recurse -Force }
