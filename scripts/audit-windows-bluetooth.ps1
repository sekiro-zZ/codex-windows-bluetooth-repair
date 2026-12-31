param(
    [switch]$Json,
    [string]$OutputPath
)

$ErrorActionPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$os = Get-CimInstance Win32_OperatingSystem
$services = @('bthserv','BTAGService','BluetoothUserService*','XboxGipSvc','XboxService') |
    ForEach-Object { Get-Service -Name $_ -ErrorAction SilentlyContinue } |
    Sort-Object Name -Unique |
    Select-Object Name, Status, StartType, DisplayName

$adapters = Get-PnpDevice -Class Bluetooth -PresentOnly -ErrorAction SilentlyContinue |
    Where-Object { $_.InstanceId -like 'USB\*' } |
    Select-Object Status, Class, FriendlyName, InstanceId, Problem

$bluetoothDevices = Get-PnpDevice -Class Bluetooth -PresentOnly -ErrorAction SilentlyContinue |
    Select-Object Status, Class, FriendlyName, InstanceId, Problem

$problemDevices = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
    Where-Object { $_.Status -ne 'OK' -or ($_.Problem -and $_.Problem -ne 'CM_PROB_NONE') } |
    Select-Object Status, Class, FriendlyName, InstanceId, Problem

$bthCore = Get-PnpDevice -ErrorAction SilentlyContinue |
    Where-Object { $_.InstanceId -match '^BTH\\MS_' } |
    Select-Object Status, Class, FriendlyName, InstanceId, Problem

$xboxDevices = Get-PnpDevice -ErrorAction SilentlyContinue |
    Where-Object {
        $_.InstanceId -match '(?i)VID_045E|BTHLE\\DEV_|00001812|Xbox|XINPUT' -or
        $_.FriendlyName -match '(?i)Xbox|Xinput|game controller'
    } |
    Select-Object Status, Class, FriendlyName, InstanceId, Problem

$audioEndpoints = Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue |
    Select-Object Status, FriendlyName, InstanceId, Problem

$profileNodes = Get-PnpDevice -ErrorAction SilentlyContinue |
    Where-Object { $_.InstanceId -match '(?i)0000110B|0000110C|0000110E|0000111E|JL_A2DP' } |
    Select-Object Status, Class, FriendlyName, InstanceId, Problem

$driverServices = Get-CimInstance Win32_SystemDriver -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '(?i)Bth|Bluetooth|Xbox|XInput|UmPass|dc1-controller|xb1usb' } |
    Select-Object Name, State, StartMode, PathName

$infNames = @(
    'bth.inf',
    'bthleenum.inf',
    'microsoft_bluetooth_a2dp.inf',
    'microsoft_bluetooth_a2dp_src.inf',
    'microsoft_bluetooth_avrcptransport.inf',
    'xinputhid.inf',
    'umpass.inf',
    'dc1-controller.inf'
)

$db = @()
foreach ($inf in $infNames) {
    $indexSub = "SYSTEM\DriverDatabase\DriverInfFiles\$inf"
    $indexKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($indexSub, $false)
    $exists = [bool]$indexKey
    $defaultValue = $null
    $active = $null
    $configurations = @()
    if ($indexKey) {
        $defaultValue = $indexKey.GetValue('')
        $active = $indexKey.GetValue('Active')
        $configurations = @($indexKey.GetValue('Configurations'))
        $indexKey.Close()
    }
    $packageExists = $false
    if ($active) {
        $pkg = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey("SYSTEM\DriverDatabase\DriverPackages\$active", $false)
        $packageExists = [bool]$pkg
        if ($pkg) { $pkg.Close() }
    }
    $db += [pscustomobject]@{
        Inf = $inf
        InfIndexExists = $exists
        DefaultPackage = @($defaultValue) -join ','
        ActivePackage = $active
        Configurations = @($configurations) -join ','
        PackageRecordExists = $packageExists
    }
}

$deviceIdChecks = @()
$deviceIdPaths = @(
    'BTH\MS_BTHLE',
    'BTHLE\GenericDevice',
    'BTHLEDevice\{00001800-0000-1000-8000-00805F9B34FB}',
    'BTHLEDevice\{00001801-0000-1000-8000-00805F9B34FB}',
    'BTHLEDevice\{0000180A-0000-1000-8000-00805F9B34FB}',
    'BTHLEDevice\GenericATTService',
    'BTHENUM\{0000110B-0000-1000-8000-00805F9B34FB}',
    'BTHENUM\{0000110C-0000-1000-8000-00805F9B34FB}',
    'BTHENUM\{0000110E-0000-1000-8000-00805F9B34FB}',
    'USB\VID_045E&PID_0B12',
    'USB\MS_COMP_XGIP10'
)
foreach ($idPath in $deviceIdPaths) {
    $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey("SYSTEM\DriverDatabase\DeviceIds\$idPath", $false)
    $values = @()
    if ($k) {
        $values = @($k.GetValueNames())
        $k.Close()
    }
    $deviceIdChecks += [pscustomobject]@{
        DeviceId = $idPath
        Exists = [bool]$k
        InfValues = $values -join ','
    }
}

$paired = @()
$devicesKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Services\BTHPORT\Parameters\Devices', $false)
if ($devicesKey) {
    foreach ($name in $devicesKey.GetSubKeyNames()) {
        $child = $devicesKey.OpenSubKey($name, $false)
        if ($child) {
            $friendly = $child.GetValue('FriendlyName')
            if ($friendly -is [byte[]]) {
                try { $friendly = [Text.Encoding]::Unicode.GetString($friendly).Trim([char]0) } catch { $friendly = '' }
            }
            $paired += [pscustomobject]@{
                Address = $name
                FriendlyName = [string]$friendly
                COD = $child.GetValue('COD')
                VID = $child.GetValue('VID')
                PID = $child.GetValue('PID')
                LastConnected = $child.GetValue('LastConnected')
            }
            $child.Close()
        }
    }
    $devicesKey.Close()
}

$report = [ordered]@{
    GeneratedAt = (Get-Date).ToString('o')
    Computer = $env:COMPUTERNAME
    IsAdministrator = $isAdmin
    OS = [pscustomobject]@{
        Caption = $os.Caption
        Version = $os.Version
        Build = $os.BuildNumber
    }
    Services = $services
    BluetoothAdapters = $adapters
    BluetoothDevices = $bluetoothDevices
    ProblemDevices = $problemDevices
    BluetoothCoreNodes = $bthCore
    DriverServices = $driverServices
    DriverDatabase = $db
    DeviceIdMappings = $deviceIdChecks
    BluetoothProfileNodes = $profileNodes
    AudioEndpoints = $audioEndpoints
    XboxDevices = $xboxDevices
    PairedBluetoothDevices = $paired
}

if ($OutputPath) {
    $jsonText = $report | ConvertTo-Json -Depth 8
    [System.IO.File]::WriteAllText($OutputPath, $jsonText, (New-Object System.Text.UTF8Encoding($false)))
    "Report saved: $OutputPath"
}
if ($Json -or $OutputPath) {
    $report | ConvertTo-Json -Depth 8
    exit 0
}

"=== Windows Bluetooth Repair Audit ==="
"Generated: $($report.GeneratedAt)  Admin: $isAdmin"
"OS: $($report.OS.Caption) $($report.OS.Version) build $($report.OS.Build)"
""
"=== Services ==="
$services | Format-Table -AutoSize | Out-String -Width 200
""
"=== Bluetooth Adapters ==="
$adapters | Format-Table -AutoSize | Out-String -Width 260
""
"=== Problem Devices (present) ==="
$problemDevices | Format-Table -AutoSize | Out-String -Width 320
""
"=== Bluetooth Core Nodes ==="
$bthCore | Format-Table -AutoSize | Out-String -Width 320
""
"=== Driver Services ==="
$driverServices | Format-Table -AutoSize | Out-String -Width 300
""
"=== DriverDatabase ==="
$db | Format-Table -AutoSize | Out-String -Width 320
""
"=== DeviceIds Mappings ==="
$deviceIdChecks | Format-Table -AutoSize | Out-String -Width 320
""
"=== Bluetooth Profile Nodes ==="
$profileNodes | Format-Table -AutoSize | Out-String -Width 340
""
"=== Audio Endpoints ==="
$audioEndpoints | Format-Table -AutoSize | Out-String -Width 340
""
"=== Xbox Devices ==="
$xboxDevices | Format-Table -AutoSize | Out-String -Width 340
""
"=== Paired Bluetooth Devices ==="
$paired | Format-Table -AutoSize | Out-String -Width 260
""
"=== Quick Hints ==="
"- CM_PROB_FAILED_INSTALL / 0xC0000490: verify DriverInfFiles, DriverPackages, DeviceIds and the exact INF spelling."
"- BLE connected but no audio: verify BTHBRB, A2DP source, AVRCP, and AudioEndpoint."
"- Xbox USB app not seeing controller: verify XboxService/GameInput, xboxgip, dc1-controller, and USB DeviceIds."
"- Volume slider ineffective: verify AVRCP nodes and BTHPORT\\Parameters\\DisableAbsoluteVolume."