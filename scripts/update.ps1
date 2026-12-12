# Updates llama.cpp (old build kept in bin\llama.old for rollback) and re-checks models.
. "$PSScriptRoot\common.ps1"
& "$PSScriptRoot\stop.ps1"
& "$PSScriptRoot\get-llama.ps1"
Write-Host "Testing the new build..."
$cfg = Get-Config
$p = Start-Server $cfg 'autocomplete'
if (Wait-Health $cfg.autocomplete.port 120 $p) {
    Write-Host "New llama.cpp works." -ForegroundColor Green
} else {
    Write-Warning "New build failed to start. Rolling back to bin\llama.old"
    Stop-Role 'autocomplete'
    if (Test-Path "$BinDir.old") { Remove-Item $BinDir -Recurse -Force; Move-Item "$BinDir.old" $BinDir }
}
Stop-Role 'autocomplete'
# Model files only change if you edit config.json (new quant/file). Download any that are missing:
& "$PSScriptRoot\install.ps1" -SkipDocs
