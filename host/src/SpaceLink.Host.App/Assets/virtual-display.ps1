# Installs, updates or removes the Virtual Display Driver for SpaceLink Host.
# Run by SpaceLink Host with administrator rights (UAC); not meant to be run by hand,
# but it can be: powershell -ExecutionPolicy Bypass -File virtual-display.ps1 -Action install ...
#
# Driver: https://github.com/VirtualDrivers/Virtual-Display-Driver release 25.7.23
#         (MIT; MttVDD.dll and mttvdd.cat signed by SignPath Foundation).
# Device node tool: nefconc.exe from https://github.com/nefarius/nefcon release v1.14.0
#         (MIT; signed by Nefarius Software Solutions e.U.).
# Both ship with SpaceLink Host (-PackageDir, its "drivers" folder), so no internet is
# needed; missing files are downloaded instead. Either way each file is copied into this
# elevated process's own folder and checked against the SHA-256 below before it is used,
# so a file changed in the (user-writable) install folder is refused.
param(
    [Parameter(Mandatory = $true)][ValidateSet('install', 'uninstall')][string]$Action,
    [string]$SettingsFile,
    [string]$PackageDir,
    [Parameter(Mandatory = $true)][string]$Log
)

$ErrorActionPreference = 'Stop'
$DriverFile = 'VirtualDisplayDriver-x86.Driver.Only.zip'
$DriverUrl = 'https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/download/25.7.23/VirtualDisplayDriver-x86.Driver.Only.zip'
$DriverSha256 = 'e24210692b442b39af763536330ce78b423f19342b7a7792c26de3944e418b3a'
$NefconExeSha256 = '99ed0d588a1eb7c4306ac59aa5bc47f7458fb70d2870957829962203c7fb989d'
$NefconUrl = 'https://github.com/nefarius/nefcon/releases/download/v1.14.0/nefcon_v1.14.0.zip'
$NefconZipSha256 = 'a15557da24a9efca203158de3b43b0eaf982db231f0194031f1ed428bc13e669'
$HardwareId = 'Root\MttVDD'
$DisplayClass = '4D36E968-E325-11CE-BFC1-08002BE10318'
$Folder = 'C:\VirtualDisplayDriver'

function Write-Log([string]$text) {
    Add-Content -Path $Log -Value ("{0:HH:mm:ss} {1}" -f (Get-Date), $text) -Encoding UTF8
}

function Assert-Hash([string]$path, [string]$sha256) {
    $actual = (Get-FileHash -Path $path -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $sha256) {
        throw "Checksum mismatch for $(Split-Path $path -Leaf) (got $actual)."
    }
}

function Get-Download([string]$url, [string]$path) {
    Write-Log "Downloading $url"
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $url -OutFile $path -UseBasicParsing
}

# The bundled copy when there is one, else a download; checked in the work folder.
function Get-Package([string]$name, [string]$url, [string]$sha256, [string]$work) {
    $path = Join-Path $work $name
    $bundled = if ($PackageDir) { Join-Path $PackageDir $name } else { $null }
    if ($bundled -and (Test-Path $bundled)) {
        Write-Log "Using the bundled $name"
        Copy-Item -Path $bundled -Destination $path -Force
    }
    else {
        Get-Download $url $path
    }
    Assert-Hash $path $sha256
    return $path
}

function Get-Nefcon([string]$work) {
    $exe = Join-Path $work 'nefconc.exe'
    $bundled = if ($PackageDir) { Join-Path $PackageDir 'nefconc.exe' } else { $null }
    if ($bundled -and (Test-Path $bundled)) {
        Write-Log 'Using the bundled nefconc.exe'
        Copy-Item -Path $bundled -Destination $exe -Force
        Assert-Hash $exe $NefconExeSha256
        return $exe
    }

    $zip = Join-Path $work 'nefcon.zip'
    Get-Download $NefconUrl $zip
    Assert-Hash $zip $NefconZipSha256
    Expand-Archive -Path $zip -DestinationPath (Join-Path $work 'nefcon') -Force
    return Join-Path $work 'nefcon\x64\nefconc.exe'
}

function Invoke-Tool([string]$exe, [string[]]$arguments) {
    Write-Log ("> {0} {1}" -f (Split-Path $exe -Leaf), ($arguments -join ' '))
    $output = & $exe @arguments 2>&1 | Out-String
    Write-Log $output.Trim()
    return $LASTEXITCODE
}

$work = Join-Path $env:TEMP ('SpaceLinkVdd-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work -Force | Out-Null
try {
    if ($Action -eq 'install') {
        $zip = Get-Package $DriverFile $DriverUrl $DriverSha256 $work
        Expand-Archive -Path $zip -DestinationPath (Join-Path $work 'driver') -Force

        # The driver reads its settings (monitor count, the modes SpaceLink Host needs)
        # from C:\VirtualDisplayDriver when it starts.
        New-Item -ItemType Directory -Path $Folder -Force | Out-Null
        Copy-Item -Path (Join-Path $work 'driver\VirtualDisplayDriver\*') -Destination $Folder -Force
        if ($SettingsFile) {
            Copy-Item -Path $SettingsFile -Destination (Join-Path $Folder 'vdd_settings.xml') -Force
        }

        $present = Get-PnpDevice -Class Display -ErrorAction SilentlyContinue | Where-Object { $_.HardwareID -contains $HardwareId }
        if (-not $present) {
            $nefcon = Get-Nefcon $work
            $code = Invoke-Tool $nefcon @('--create-device-node', '--hardware-id', $HardwareId, '--class-name', 'Display', '--class-guid', $DisplayClass)
            if ($code -ne 0) { throw "Creating the device failed ($code)." }
        }
        $code = Invoke-Tool 'pnputil.exe' @('/add-driver', (Join-Path $Folder 'MttVDD.inf'), '/install')
        # 0 installed, 259 (ERROR_NO_MORE_ITEMS) already up to date, 3010 reboot needed.
        if ($code -ne 0 -and $code -ne 259 -and $code -ne 3010) { throw "Installing the driver failed ($code)." }

        if ($present) {
            # Already installed (an update): restart it so it reads the new settings.
            foreach ($device in @($present)) {
                $code = Invoke-Tool 'pnputil.exe' @('/restart-device', $device.InstanceId)
                if ($code -ne 0 -and $code -ne 3010) { throw "Restarting the driver failed ($code)." }
            }
        }
        Write-Log 'Installed.'
        exit 0
    }

    $nefcon = Get-Nefcon $work
    $code = Invoke-Tool $nefcon @('--remove-device-node', '--hardware-id', $HardwareId, '--class-guid', $DisplayClass)
    if ($code -ne 0) { throw "Removing the device failed ($code)." }
    Remove-Item -Path $Folder -Recurse -Force -ErrorAction SilentlyContinue
    Write-Log 'Removed.'
    exit 0
}
catch {
    Write-Log ("Failed: " + $_.Exception.Message)
    exit 1
}
finally {
    Remove-Item -Path $work -Recurse -Force -ErrorAction SilentlyContinue
}
