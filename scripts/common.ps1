# Shared helpers. Dot-source this: . "$PSScriptRoot\common.ps1"
$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
$ConfigPath = Join-Path $Root 'config.json'
$BinDir = Join-Path $Root 'bin\llama'
$ModelDir = Join-Path $Root 'models'
$LogDir = Join-Path $Root 'logs'
$RunDir = Join-Path $Root 'run'
foreach ($d in $ModelDir, $LogDir, $RunDir) { if (-not (Test-Path $d)) { New-Item -ItemType Directory $d | Out-Null } }

function Get-Config { Get-Content $ConfigPath -Raw | ConvertFrom-Json }
function Save-Config($cfg) { $cfg | ConvertTo-Json -Depth 10 | Out-File $ConfigPath -Encoding utf8 }

function Get-RamGB { [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB) }

function Get-MainModelFile($cfg) {
    $q = $cfg.quant
    if ($q -eq 'auto') { if ((Get-RamGB) -ge 30) { $q = '32' } else { $q = '16' } }
    return $cfg.main.files.$q
}

function Get-ServerExe {
    $exe = Join-Path $BinDir 'llama-server.exe'
    if (-not (Test-Path $exe)) { throw "llama-server.exe not found. Run install.bat first." }
    return $exe
}

# Build llama-server arguments for one role: main | fast | autocomplete | embed
function Get-ServerArgs($cfg, [string]$role, [int]$nCpuMoe = -1) {
    $m = $cfg.$role
    $file = if ($role -eq 'main') { Get-MainModelFile $cfg } else { $m.file }
    # quoted: PS 5.1 Start-Process does not quote args, and this folder path has spaces
    $a = @('-m', ('"' + (Join-Path $ModelDir $file) + '"'), '--host', $cfg.host, '--port', $m.port,
           '-c', $m.ctx, '-ngl', $m.ngl, '-t', $m.threads, '--alias', $m.name, '--metrics', '--no-webui')
    switch ($role) {
        'main' {
            $moe = if ($nCpuMoe -ge 0) { $nCpuMoe } else { $m.n_cpu_moe }
            $s = $m.sampling
            $a += @('--n-cpu-moe', $moe, '--jinja', '-fa', $m.flash_attn,
                    '--cache-type-k', $m.kv_cache_type, '--cache-type-v', $m.kv_cache_type,
                    '--temp', $s.temp, '--top-p', $s.top_p, '--top-k', $s.top_k, '--repeat-penalty', $s.repeat_penalty)
        }
        'fast' { $a += @('--jinja', '-fa', 'on') }
        'embed' { $a += @('--embedding', '--pooling', 'mean', '-b', '8192', '-ub', '8192') }
    }
    return $a
}

function Start-Server($cfg, [string]$role, [int]$nCpuMoe = -1) {
    $exe = Get-ServerExe
    $sargs = Get-ServerArgs $cfg $role $nCpuMoe
    $log = Join-Path $LogDir "$role.log"
    $p = Start-Process -FilePath $exe -ArgumentList $sargs -WindowStyle Hidden -PassThru `
        -RedirectStandardError $log -RedirectStandardOutput (Join-Path $LogDir "$role.out.log")
    Set-Content (Join-Path $RunDir "$role.pid") $p.Id
    return $p
}

function Wait-Health([int]$port, [int]$timeoutSec = 300, $proc = $null) {
    $t = [Diagnostics.Stopwatch]::StartNew()
    while ($t.Elapsed.TotalSeconds -lt $timeoutSec) {
        if ($proc -and $proc.HasExited) { return $false }
        try { $r = Invoke-RestMethod "http://127.0.0.1:$port/health" -TimeoutSec 2; if ($r.status -eq 'ok') { return $true } } catch {}
        Start-Sleep -Milliseconds 1000
    }
    return $false
}

function Stop-Role([string]$role) {
    $pidFile = Join-Path $RunDir "$role.pid"
    if (Test-Path $pidFile) {
        $id = [int](Get-Content $pidFile)
        $p = Get-Process -Id $id -ErrorAction SilentlyContinue
        if ($p -and $p.ProcessName -eq 'llama-server') { Stop-Process -Id $id -Force; Write-Host "Stopped $role (pid $id)" }
        Remove-Item $pidFile -Force
    }
}

function Get-ActiveRoles($cfg) {
    $roles = @()
    if ($cfg.fast.enabled) { $roles += 'fast' } elseif ($cfg.main.enabled) { $roles += 'main' }
    if ($cfg.autocomplete.enabled) { $roles += 'autocomplete' }
    if ($cfg.embed.enabled) { $roles += 'embed' }
    return $roles
}
