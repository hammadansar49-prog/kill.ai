# Shows running servers, RAM / VRAM use and last measured speed
. "$PSScriptRoot\common.ps1"
$cfg = Get-Config
Write-Host "llama.cpp: $(if (Test-Path "$BinDir\VERSION.txt") { Get-Content "$BinDir\VERSION.txt" } else { 'not installed' })"
foreach ($role in 'main', 'fast', 'autocomplete', 'embed') {
    $port = $cfg.$role.port
    $pidFile = Join-Path $RunDir "$role.pid"
    $proc = if (Test-Path $pidFile) { Get-Process -Id ([int](Get-Content $pidFile)) -ErrorAction SilentlyContinue }
    if (-not $proc) { Write-Host ("{0,-13} stopped" -f $role); continue }
    $speed = ''
    try {
        $m = Invoke-WebRequest "http://127.0.0.1:$port/metrics" -UseBasicParsing -TimeoutSec 2
        $line = ($m.Content -split "`n") | Where-Object { $_ -match '^llamacpp:predicted_tokens_seconds' } | Select-Object -First 1
        if ($line) { $speed = '{0:N1} tok/s' -f [double]($line -split ' ')[-1] }
    } catch {}
    Write-Host ("{0,-13} running  :{1}  pid {2}  RAM {3:N1} GB  {4}" -f $role, $port, $proc.Id, ($proc.WorkingSet64 / 1GB), $speed) -ForegroundColor Green
}
$os = Get-CimInstance Win32_OperatingSystem
Write-Host ("System RAM used: {0:N1} / {1:N1} GB" -f (($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1MB), ($os.TotalVisibleMemorySize / 1MB))
try {
    $v = (Get-Counter '\GPU Adapter Memory(*)\Dedicated Usage' -ErrorAction Stop).CounterSamples | Measure-Object CookedValue -Maximum
    Write-Host ("GPU VRAM used:   {0:N1} / 8.0 GB" -f ($v.Maximum / 1GB))
} catch { Write-Host "GPU VRAM used:   (counter not available - check Task Manager > Performance > GPU)" }
