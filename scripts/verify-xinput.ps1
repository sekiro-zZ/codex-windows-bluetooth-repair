param(
    [uint32]$Index = 0,
    [int]$WatchSeconds = 0,
    [double]$RumbleSeconds = 0,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
if (-not ('XInputSkill.Native' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
namespace XInputSkill {
    public static class Native {
        [StructLayout(LayoutKind.Sequential)]
        public struct XINPUT_GAMEPAD {
            public ushort wButtons;
            public byte bLeftTrigger;
            public byte bRightTrigger;
            public short sThumbLX;
            public short sThumbLY;
            public short sThumbRX;
            public short sThumbRY;
        }
        [StructLayout(LayoutKind.Sequential)]
        public struct XINPUT_STATE {
            public uint dwPacketNumber;
            public XINPUT_GAMEPAD Gamepad;
        }
        [StructLayout(LayoutKind.Sequential)]
        public struct XINPUT_VIBRATION {
            public ushort wLeftMotorSpeed;
            public ushort wRightMotorSpeed;
        }
        [DllImport("xinput1_4.dll", EntryPoint="XInputGetState")]
        public static extern uint XInputGetState(uint dwUserIndex, out XINPUT_STATE pState);
        [DllImport("xinput1_4.dll", EntryPoint="XInputSetState")]
        public static extern uint XInputSetState(uint dwUserIndex, ref XINPUT_VIBRATION pVibration);
    }
}
"@
}

function Get-XInputSnapshot {
    $state = New-Object XInputSkill.Native+XINPUT_STATE
    $result = [XInputSkill.Native]::XInputGetState([uint32]$Index, [ref]$state)
    $buttons = ''
    try { $buttons = '{0:X4}' -f $state.Gamepad.wButtons } catch { $buttons = '0000' }
    [pscustomobject]@{
        Result = $result
        Connected = ($result -eq 0)
        Packet = $state.dwPacketNumber
        Buttons = $buttons
        LeftTrigger = $state.Gamepad.bLeftTrigger
        RightTrigger = $state.Gamepad.bRightTrigger
        LeftX = $state.Gamepad.sThumbLX
        LeftY = $state.Gamepad.sThumbLY
        RightX = $state.Gamepad.sThumbRX
        RightY = $state.Gamepad.sThumbRY
    }
}

$snapshots = @()
$lastSignature = $null
$deadline = (Get-Date).AddSeconds([Math]::Max(0, $WatchSeconds))
do {
    $snap = Get-XInputSnapshot
    $signature = "$($snap.Result)|$($snap.Packet)|$($snap.Buttons)|$($snap.LeftTrigger)|$($snap.RightTrigger)|$($snap.LeftX)|$($snap.LeftY)|$($snap.RightX)|$($snap.RightY)"
    if ($signature -ne $lastSignature) {
        $snapshots += $snap
        $lastSignature = $signature
    }
    if ((Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 125 }
} while ((Get-Date) -lt $deadline)

$rumbleResult = $null
if ($RumbleSeconds -gt 0) {
    if (-not (Get-XInputSnapshot).Connected) {
        $rumbleResult = 1167
    } else {
        $v = New-Object XInputSkill.Native+XINPUT_VIBRATION
        $v.wLeftMotorSpeed = 32767
        $v.wRightMotorSpeed = 32767
        $rumbleResult = [XInputSkill.Native]::XInputSetState([uint32]$Index, [ref]$v)
        Start-Sleep -Milliseconds ([int]($RumbleSeconds * 1000))
        $v.wLeftMotorSpeed = 0
        $v.wRightMotorSpeed = 0
        [XInputSkill.Native]::XInputSetState([uint32]$Index, [ref]$v) | Out-Null
    }
}

$output = [ordered]@{
    Index = $Index
    Snapshots = $snapshots
    RumbleResult = $rumbleResult
    Notes = 'Result 0 means success/connected. Result 1167 means the controller is not connected.'
}
if ($Json) {
    $output | ConvertTo-Json -Depth 6
} else {
    "XInput controller index: $Index"
    foreach ($s in $snapshots) {
        "Result=$($s.Result) Connected=$($s.Connected) Packet=$($s.Packet) Buttons=$($s.Buttons) LT=$($s.LeftTrigger) RT=$($s.RightTrigger) LX=$($s.LeftX) LY=$($s.LeftY) RX=$($s.RightX) RY=$($s.RightY)"
    }
    if ($null -ne $rumbleResult) { "Rumble result: $rumbleResult" }
    if (($snapshots | Select-Object -First 1).Result -eq 1167) { 'Controller not connected or asleep. Wake it and retry.' }
}