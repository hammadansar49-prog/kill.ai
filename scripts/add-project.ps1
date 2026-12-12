# Prepares one repo for LocalAI: rules file + filesystem MCP scoped to that folder only.
# Usage: add-project.bat "C:\path\to\repo"   (or drag the folder onto add-project.bat)
param([string]$Project = (Get-Location).Path)
. "$PSScriptRoot\common.ps1"
$Project = (Resolve-Path $Project).Path
if ($Project -eq $Root) { throw "Pass the path of your project, not the LocalAI folder." }

$rules = Join-Path $Project '.continuerules'
if (-not (Test-Path $rules)) { Copy-Item (Join-Path $Root 'templates\.continuerules') $rules; Write-Host "Created .continuerules - fill in the <...> parts." }
else { Write-Host ".continuerules already exists - left as is." }

$mcpDir = Join-Path $Project '.continue\mcpServers'
New-Item -ItemType Directory $mcpDir -Force | Out-Null
$fwd = $Project -replace '\\', '/'
$yaml = @"
name: Project filesystem
version: 1.0.0
schema: v1
mcpServers:
  - name: filesystem
    command: npx
    args: ["--prefer-offline", "-y", "@modelcontextprotocol/server-filesystem", "$fwd"]
"@
[IO.File]::WriteAllText((Join-Path $mcpDir 'filesystem.yaml'), $yaml, (New-Object Text.UTF8Encoding $false))
Write-Host "Filesystem tool scoped to: $Project"

# Keep secrets out of git
$gi = Join-Path $Project '.gitignore'
$lines = if (Test-Path $gi) { Get-Content $gi } else { @() }
$add = @('.env', '.env*.local', '.aider*') | Where-Object { $lines -notcontains $_ }
if ($add) { Add-Content $gi ($add -join "`n"); Write-Host "Added to .gitignore: $($add -join ', ')" }

if (-not (Test-Path (Join-Path $Project '.git'))) { Write-Warning "Not a git repo. Aider needs git: run 'git init' in the project first." }
