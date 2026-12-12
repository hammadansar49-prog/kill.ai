# Auto-tunes main.n_cpu_moe: lower value = more experts on GPU = faster, until VRAM runs out.
# Qwen3-Coder-30B-A3B has 48 layers. Saves the fastest working value to config.json.
param([int[]]$Values = @(48, 40, 34, 30, 26, 22, 18))
. "$PSScriptRoot\common.ps1"
$cfg = Get-Config
& "$PSScriptRoot\stop.ps1" | Out-Null
$port = $cfg.main.port
$prompt = 'Write a TypeScript function that debounces another function. Include types.'
$best = $null; $bestTps = 0
# Load autocomplete too, so the test uses the same VRAM as daily use
if ($cfg.autocomplete.enabled) { $ac = Start-Server $cfg 'autocomplete'; [void](Wait-Health $cfg.autocomplete.port 120 $ac) }

foreach ($n in $Values) {
    Write-Host "n_cpu_moe=$n ... " -NoNewline
    $p = Start-Server $cfg 'main' $n
    Set-Content (Join-Path $RunDir 'bench.pid') $p.Id
    if (-not (Wait-Health $port 600 $p)) {
        Write-Host "failed to load (likely out of VRAM) - stopping search" -ForegroundColor Yellow
        Stop-Role 'bench'; Stop-Role 'main'; break
    }
    try {
        $body = @{ prompt = $prompt; n_predict = 160; cache_prompt = $false } | ConvertTo-Json
        $r = Invoke-RestMethod "http://127.0.0.1:$port/completion" -Method Post -Body $body -ContentType 'application/json' -TimeoutSec 600
        $tps = [math]::Round($r.timings.predicted_per_second, 2)
        $pp = [math]::Round($r.timings.prompt_per_second, 1)
        Write-Host "$tps tok/s generate, $pp tok/s prompt" -ForegroundColor Green
        if ($tps -gt $bestTps) { $bestTps = $tps; $best = $n }
    } catch { Write-Host "request failed: $($_.Exception.Message)" -ForegroundColor Yellow; Stop-Role 'bench'; Stop-Role 'main'; break }
    Stop-Role 'bench'; Stop-Role 'main'
    Start-Sleep 3
}

Stop-Role 'autocomplete'
if ($null -ne $best) {
    # keep 2 layers of headroom: long contexts use more VRAM than this short test
    $safe = [math]::Min(48, $best + 2)
    $cfg.main.n_cpu_moe = $safe
    Save-Config $cfg
    Write-Host "`nBest: n_cpu_moe=$best ($bestTps tok/s). Saved $safe to config.json (2 layers headroom)." -ForegroundColor Cyan
} else { Write-Host "No setting worked. See logs\main.log." -ForegroundColor Red }
