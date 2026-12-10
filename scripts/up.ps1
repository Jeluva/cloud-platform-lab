<#
.SYNOPSIS
  Levanta el laboratorio en Windows. Es un envoltorio de up.sh: busca bash (Git for Windows)
  y le pasa los flags como variables de entorno.
.EXAMPLE
  .\scripts\up.ps1
  .\scripts\up.ps1 -SkipLinkerd -SkipArgoCD      # modo poca RAM
  .\scripts\up.ps1 -GitOps                       # ArgoCD + app-of-apps (repo ya pushed)
#>
param(
  [switch]$SkipMonitoring,
  [switch]$SkipKafka,
  [switch]$SkipLinkerd,
  [switch]$SkipArgoCD,
  [switch]$GitOps,
  [string]$ClusterName = "platform-lab"
)
$ErrorActionPreference = "Stop"

$bash = (Get-Command bash -ErrorAction SilentlyContinue).Source
if (-not $bash -or $bash -like "*\System32\bash.exe") {
  # bash.exe de System32 es WSL; preferimos Git Bash
  foreach ($c in @("$env:ProgramFiles\Git\bin\bash.exe", "${env:ProgramFiles(x86)}\Git\bin\bash.exe")) {
    if (Test-Path $c) { $bash = $c; break }
  }
}
if (-not $bash) { throw "No encontre bash. Instala Git for Windows (incluye Git Bash)." }

# kind, helm y kubectl instalados con winget quedan aca
$env:PATH += ";$env:LOCALAPPDATA\Microsoft\WinGet\Links;$env:ProgramFiles\Docker\Docker\resources\bin"

$env:CLUSTER_NAME = $ClusterName
$env:SKIP_MONITORING = if ($SkipMonitoring) { "1" } else { "0" }
$env:SKIP_KAFKA      = if ($SkipKafka)      { "1" } else { "0" }
$env:SKIP_LINKERD    = if ($SkipLinkerd)    { "1" } else { "0" }
$env:SKIP_ARGOCD     = if ($SkipArgoCD)     { "1" } else { "0" }
$env:GITOPS          = if ($GitOps)         { "1" } else { "0" }

$script = Join-Path $PSScriptRoot "up.sh"
& $bash $script
exit $LASTEXITCODE
