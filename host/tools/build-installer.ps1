# Builds the SpaceLink Host setup file to give to other people:
#   host\dist\SpaceLinkHost-Setup-<version>.exe
#
#   powershell -ExecutionPolicy Bypass -File host\tools\build-installer.ps1 [-SkipWeb]
#
# Steps: web client (flutter build web, skipped with -SkipWeb), a self-contained Release
# host (the target PC needs no .NET), then Inno Setup 6 (winget install JRSoftware.InnoSetup).
# The setup is not code-signed: Windows SmartScreen shows "unknown publisher" until it is.
param([switch]$SkipWeb)
$ErrorActionPreference = 'Stop'
$repo = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$publish = Join-Path $repo 'host\publish-setup'
$dist = Join-Path $repo 'host\dist'

$iscc = @(
    (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
    (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe')
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { throw 'Inno Setup 6 not found. Install it: winget install JRSoftware.InnoSetup' }

if (-not $SkipWeb) {
    Push-Location (Join-Path $repo 'client')
    try {
        flutter build web --no-web-resources-cdn
        if ($LASTEXITCODE -ne 0) { throw 'Web client build failed.' }
    } finally { Pop-Location }
}

$version = ([xml](Get-Content (Join-Path $repo 'host\Directory.Build.props'))).Project.PropertyGroup.Version
if (Test-Path $publish) { Remove-Item $publish -Recurse -Force }
dotnet publish (Join-Path $repo 'host\src\SpaceLink.Host.App') -c Release -r win-x64 --self-contained true -o $publish
if ($LASTEXITCODE -ne 0) { throw 'Host build failed.' }
if (-not (Test-Path (Join-Path $publish 'web\index.html'))) { Write-Warning 'No web client in the build: browsers will get nothing from the host.' }

& $iscc "/DAppVersion=$version" "/DSourceDir=$publish" "/DOutputDir=$dist" (Join-Path $repo 'host\installer\SpaceLinkHost.iss')
if ($LASTEXITCODE -ne 0) { throw 'Inno Setup failed.' }
Write-Host "Setup: $(Join-Path $dist "SpaceLinkHost-Setup-$version.exe")"
