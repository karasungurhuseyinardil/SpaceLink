# Builds SpaceLink Host (Release) and installs it for the current user:
#   %LOCALAPPDATA%\Programs\SpaceLink Host, with shortcuts on the desktop and in the Start menu.
# Run again to update; settings, paired devices and the certificate are kept (they live in
# %APPDATA%\SpaceLink and the user's certificate store, not in the install folder).
#
#   powershell -ExecutionPolicy Bypass -File host\tools\install-host.ps1
#
# Build the web client first if it changed (client: flutter build web --no-web-resources-cdn);
# the host serves client\build\web.
$ErrorActionPreference = 'Stop'
$repo = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$publish = Join-Path $repo 'host\publish'
$dest = Join-Path $env:LOCALAPPDATA 'Programs\SpaceLink Host'

if (Test-Path $publish) { Remove-Item $publish -Recurse -Force }
dotnet publish (Join-Path $repo 'host\src\SpaceLink.Host.App') -c Release -r win-x64 --self-contained false -o $publish
if ($LASTEXITCODE -ne 0) { throw 'Build failed.' }

# Closing the running host ends its sessions; clients reconnect by themselves.
Get-Process SpaceLink.Host.App -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 2

New-Item -ItemType Directory -Force $dest | Out-Null
Copy-Item -Path (Join-Path $publish '*') -Destination $dest -Recurse -Force
$exe = Join-Path $dest 'SpaceLink.Host.App.exe'

$shell = New-Object -ComObject WScript.Shell
foreach ($folder in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'))) {
    $link = $shell.CreateShortcut((Join-Path $folder 'SpaceLink Host.lnk'))
    $link.TargetPath = $exe
    $link.WorkingDirectory = $dest
    $link.IconLocation = "$exe,0"
    $link.Description = 'SpaceLink Host'
    $link.Save()
}

Start-Process $exe
Write-Host "Installed to $dest"
