# Installs or removes the Virtual Display Driver for SpaceLink Host.
# Run by SpaceLink Host with administrator rights (UAC); not meant to be run by hand,
# but it can be: powershell -ExecutionPolicy Bypass -File virtual-display.ps1 -Action install ...
#
# Driver: https://github.com/VirtualDrivers/Virtual-Display-Driver release 25.7.23
#         (MIT; MttVDD.dll and mttvdd.cat signed by SignPath Foundation).
# Device node tool: https://github.com/nefarius/nefcon release v1.14.0.
# Both downloads are checked against the SHA-256 below before anything is installed.
param(
    [Parameter(Mandatory = $true)][ValidateSet('install', 'uninstall')][string]$Action,
    [string]$SettingsFile,
    [Parameter(Mandatory = $true)][string]$Log
)

$ErrorActionPreference = 'Stop'
$DriverUrl = 'https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/download/25.7.23/VirtualDisplayDriver-x86.Driver.Only.zip'
$DriverSha256 = 'e24210692b442b39af763536330ce78b423f19342b7a7792c26de3944e418b3a'
$NefconUrl = 'https://github.com/nefarius/nefcon/releases/download/v1.14.0/nefcon_v1.14.0.zip'
$NefconSha256 = 'a15557da24a9efca203158de3b43b0eaf982db231f0194031f1ed428bc13e669'
$HardwareId = 'Root\MttVDD'
$DisplayClass = '4D36E968-E325-11CE-BFC1-08002BE10318'
$Folder = 'C:\VirtualDisplayDriver'

function Write-Log([string]$text) {
    Add-Content -Path $Log -Value ("{0:HH:mm:ss} {1}" -f (Get-Date), $text) -Encoding UTF8
}

function Get-Checked([string]$url, [string]$sha256, [string]$path) {
    Write-Log "Downloading $url"
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $url -OutFile $path -UseBasicParsing
    $actual = (Get-FileHash -Path $path -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $sha256) {
        throw "Checksum mismatch for $url (got $actual)."
    }
}

function Get-Nefcon([string]$work) {
    $zip = Join-Path $work 'nefcon.zip'
    Get-Checked $NefconUrl $NefconSha256 $zip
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
        $zip = Join-Path $work 'driver.zip'
        Get-Checked $DriverUrl $DriverSha256 $zip
        Expand-Archive -Path $zip -DestinationPath (Join-Path $work 'driver') -Force
        $nefcon = Get-Nefcon $work

        # The driver reads its settings (the modes SpaceLink Host needs) from C:\VirtualDisplayDriver.
        New-Item -ItemType Directory -Path $Folder -Force | Out-Null
        Copy-Item -Path (Join-Path $work 'driver\VirtualDisplayDriver\*') -Destination $Folder -Force
        if ($SettingsFile) {
            Copy-Item -Path $SettingsFile -Destination (Join-Path $Folder 'vdd_settings.xml') -Force
        }

        $present = Get-PnpDevice -Class Display -ErrorAction SilentlyContinue | Where-Object { $_.HardwareID -contains $HardwareId }
        if (-not $present) {
            $code = Invoke-Tool $nefcon @('--create-device-node', '--hardware-id', $HardwareId, '--class-name', 'Display', '--class-guid', $DisplayClass)
            if ($code -ne 0) { throw "Creating the device failed ($code)." }
        }
        $code = Invoke-Tool 'pnputil.exe' @('/add-driver', (Join-Path $Folder 'MttVDD.inf'), '/install')
        # 0 installed, 259 (ERROR_NO_MORE_ITEMS) already up to date, 3010 reboot needed.
        if ($code -ne 0 -and $code -ne 259 -and $code -ne 3010) { throw "Installing the driver failed ($code)." }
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
