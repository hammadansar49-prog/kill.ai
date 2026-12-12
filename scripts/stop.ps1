# Stops only the servers this folder started (tracked by PID files in run\)
. "$PSScriptRoot\common.ps1"
foreach ($role in 'main', 'fast', 'autocomplete', 'embed', 'bench') { Stop-Role $role }
Write-Host "All LocalAI servers stopped."
