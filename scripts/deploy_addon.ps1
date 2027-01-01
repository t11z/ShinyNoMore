param(
    [string]$WowForeverPath = "C:\Program Files (x86)\World of Warcraft\_forever_",
    [switch]$Clean
)

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$SourceDir = Join-Path $RepoRoot "ShinyNoMore"
$TargetDir = Join-Path $WowForeverPath "Interface\AddOns\ShinyNoMore"

if (-not (Test-Path $SourceDir)) {
    throw "Source directory not found: $SourceDir"
}

if (-not (Test-Path $WowForeverPath)) {
    throw "WoW Forever path not found: $WowForeverPath (pass -WowForeverPath <path>)"
}

$AddOnsParent = Join-Path $WowForeverPath "Interface\AddOns"
if (-not (Test-Path $AddOnsParent)) {
    New-Item -ItemType Directory -Path $AddOnsParent -Force | Out-Null
}

if ($Clean -and (Test-Path $TargetDir)) {
    Remove-Item -Path $TargetDir -Recurse -Force
}

if (-not (Test-Path $TargetDir)) {
    New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
}

Copy-Item -Path (Join-Path $SourceDir "*") -Destination $TargetDir -Recurse -Force
Write-Host "Deployed ShinyNoMore to: $TargetDir" -ForegroundColor Green
Write-Host "In WoW Forever: /console scriptErrors 1 and /reload (or full restart)." -ForegroundColor Cyan
