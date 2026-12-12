# Starts the model servers listed as enabled in config.json
param([switch]$Fast)
. "$PSScriptRoot\common.ps1"
$cfg = Get-Config
if ($Fast) { $cfg.fast.enabled = $true }

foreach ($role in Get-ActiveRoles $cfg) {
    $port = $cfg.$role.port
    try { if ((Invoke-RestMethod "http://127.0.0.1:$port/health" -TimeoutSec 2).status -eq 'ok') { Write-Host "$role already running on :$port"; continue } } catch {}
    Write-Host "Starting $role on :$port ..." -NoNewline
    $p = Start-Server $cfg $role
    if (Wait-Health $port 600 $p) { Write-Host " ready" -ForegroundColor Green }
    else {
        Write-Host " FAILED" -ForegroundColor Red
        Write-Host "Last log lines (logs\$role.log):"
        Get-Content (Join-Path $LogDir "$role.log") -Tail 15
        if ($role -eq 'main') { Write-Host "Out of VRAM? Run benchmark.bat, or raise main.n_cpu_moe in config.json." -ForegroundColor Yellow }
    }
}
Write-Host "`nAPI: http://127.0.0.1:$($cfg.main.port)/v1   (open VS Code and use Continue, or run 'aider' in a repo)"
