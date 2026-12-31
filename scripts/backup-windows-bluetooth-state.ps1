param(
    [string]$OutputDirectory = (Join-Path $env:USERPROFILE 'Documents\BluetoothRepairBackups')
)

$ErrorActionPreference = 'Stop'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    throw 'Run this script from an elevated PowerShell window. It only creates a backup and does not modify drivers.'
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backup = Join-Path $OutputDirectory $stamp
New-Item -ItemType Directory -Path $backup -Force | Out-Null

function Export-RegistryKey([string]$HivePath, [string]$FileName) {
    $target = Join-Path $backup $FileName
    & reg.exe export $HivePath $target /y | Out-Null
    if (Test-Path -LiteralPath $target) { "Exported: $target" } else { "Skipped or inaccessible: $HivePath" }
}

Export-RegistryKey 'HKLM\SYSTEM\CurrentControlSet\Services\BTHPORT\Parameters' 'BTHPORT-Parameters.reg'
Export-RegistryKey 'HKLM\SYSTEM\CurrentControlSet\Control\Class\{e0cbf06c-cd8b-4647-bb8a-263b43f0f974}' 'Bluetooth-Class.reg'
Export-RegistryKey 'HKLM\SYSTEM\CurrentControlSet\Enum\BTH' 'Enum-BTH.reg'
Export-RegistryKey 'HKLM\SYSTEM\CurrentControlSet\Enum\BTHLE' 'Enum-BTHLE.reg'
Export-RegistryKey 'HKLM\SYSTEM\CurrentControlSet\Enum\BTHENUM' 'Enum-BTHENUM.reg'
Export-RegistryKey 'HKLM\SYSTEM\DriverDatabase\DriverInfFiles' 'DriverInfFiles.reg'
Export-RegistryKey 'HKLM\SYSTEM\DriverDatabase\DeviceIds' 'DeviceIds.reg'

& pnputil.exe /enum-drivers 2>&1 | Out-File -FilePath (Join-Path $backup 'pnputil-enum-drivers.txt') -Encoding utf8
& pnputil.exe /enum-devices 2>&1 | Out-File -FilePath (Join-Path $backup 'pnputil-enum-devices.txt') -Encoding utf8
Get-PnpDevice -ErrorAction SilentlyContinue | Select-Object Status,Class,FriendlyName,InstanceId,Problem |
    Export-Csv -LiteralPath (Join-Path $backup 'pnp-devices.csv') -NoTypeInformation -Encoding UTF8
Get-CimInstance Win32_SystemDriver -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '(?i)Bth|Bluetooth|Xbox|XInput|UmPass|dc1-controller|xb1usb' } |
    Select-Object Name,State,StartMode,PathName | Export-Csv -LiteralPath (Join-Path $backup 'bluetooth-driver-services.csv') -NoTypeInformation -Encoding UTF8
Get-PnpDevice -Class AudioEndpoint -ErrorAction SilentlyContinue |
    Select-Object Status,FriendlyName,InstanceId,Problem | Export-Csv -LiteralPath (Join-Path $backup 'audio-endpoints.csv') -NoTypeInformation -Encoding UTF8

''
"Backup complete: $backup"
'This backup does not change the system.'
'Restore registry files with reg import in an elevated shell only after inspecting the target machine and confirming the change.'
'Driver package backups can be exported per driver with: pnputil /export-driver <oem-name-or-inf> <folder>'
'Reboot or reconnect the device after a rollback, then verify the PnP status and actual function.'