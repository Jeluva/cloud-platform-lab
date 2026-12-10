<#
.SYNOPSIS
  Borra el cluster kind del laboratorio (envoltorio de down.sh).
#>
param([string]$ClusterName = "platform-lab")
$ErrorActionPreference = "Stop"
$env:PATH += ";$env:LOCALAPPDATA\Microsoft\WinGet\Links;$env:ProgramFiles\Docker\Docker\resources\bin"
kind delete cluster --name $ClusterName
exit $LASTEXITCODE
