# Codex Windows Bluetooth Repair Skill

![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)
![Platform: Windows 10/11](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-blue.svg)
![Type: Codex Skill](https://img.shields.io/badge/type-Codex%20skill-0A6F78.svg)

A community Codex skill for safely diagnosing and repairing Windows Bluetooth controller and headset problems. It focuses on real failure layers that are easy to miss: PnP driver bindings, the three-layer DriverDatabase, BLE versus classic Bluetooth audio, A2DP/AVRCP profiles, Xbox USB drivers, Xbox Accessories/GameInput services, firmware, and Windows Bluetooth volume control.

This is not a one-click driver cleaner. The skill starts read-only, requires backups and an elevated shell for changes, and verifies actual input, audio, volume, and rumble instead of relying only on a green Device Manager icon.

## What it helps with

Use this skill when a Windows Bluetooth device has one or more of these symptoms:

- A Bluetooth device reports `CM_PROB_FAILED_INSTALL`, `STATUS_PNP_NO_COMPAT_DRIVERS` (`0xC0000490`), or another no-compatible-driver state.
- A device works immediately after a manual binding but fails again after reconnect or re-pairing.
- An Xbox Wireless Controller pairs but disconnects or powers off after a few seconds.
- Xbox Accessories does not detect a USB-connected Xbox controller.
- An Xbox controller works over USB but shows a legacy `xb1usb` driver instead of the current `dc1-controller` driver.
- A Bluetooth headset connects, but Windows does not expose it as a Stereo/A2DP audio output.
- A Bluetooth headset is recognized as an audio device, but the Windows volume slider has no effect.
- `XInputGetState` or `XInputSetState` needs to be verified directly.
- Driver files exist, but the three DriverDatabase layers (`DriverInfFiles`, `DriverPackages`, `DeviceIds`) are missing or inconsistent.

## Why this skill exists

A Bluetooth failure is usually a chain, not a single missing registry value:

```text
driver file
  -> INF package record
  -> DriverDatabase index
  -> DeviceIds hardware mapping
  -> per-device binding
  -> profile driver (BthEnum / BthLEEnum / BthA2dp / Avrcp / xinputhid)
  -> Windows service / app / firmware
  -> actual input, audio, volume, or rumble verification
```

This skill captures exact failure modes observed in a real Windows 11 repair:

- Why “Bluetooth connected” does not mean headphone audio is ready.
- Why a one-off device binding is not enough if `DeviceIds` or the package index is missing.
- Why unpair/re-pair wipes one-off A2DP/AVRCP bindings, and how three-layer registration makes headset audio persistent.
- The difference between classic Bluetooth, BLE, A2DP, AVRCP, HID-over-GATT, and XInput.
- Why `00001812` must stay on `xinputhid.inf` instead of a generic ATT service.
- Why an old `xb1usb.inf` can mask the current `dc1-controller.inf`.
- Why AVRCP and Bluetooth absolute volume affect headphone volume separately.
- How to verify actual input and rumble through XInput.

## Requirements

- Windows 10 or Windows 11.
- Windows PowerShell 5.1+.
- Administrator access for any driver, service, or registry change.
- A controller/headset to test with.
- Codex desktop/CLI if using it as a skill; the audit and XInput scripts can also be used standalone.

## Install as a Codex skill

Clone the published repository into your personal skills directory:

```powershell
git clone https://github.com/sekiro-zZ/codex-windows-bluetooth-repair.git "$HOME\.codex\skills\windows-bluetooth-repair"
```

Or download the ZIP, extract it, and place the folder at:

```text
%USERPROFILE%\.codex\skills\windows-bluetooth-repair
```

Restart Codex or open a new conversation, then invoke the skill explicitly:

```text
$windows-bluetooth-repair My Xbox controller connects over Bluetooth and then powers off. Diagnose it read-only first.
```

## Use it in Codex

The skill is designed to be triggered explicitly or by symptom descriptions.

```text
$windows-bluetooth-repair Check why my Bluetooth headset appears connected but has no Stereo audio endpoint.
```

```text
$windows-bluetooth-repair My headset is recognized as an audio device, but the Windows volume slider does not change the volume.
```

```text
$windows-bluetooth-repair Diagnose why Xbox Accessories cannot see my USB-connected controller.
```

The skill should:

1. Run read-only diagnostics first.
2. Identify the failed layer.
3. Back up relevant state before any write.
4. Apply the smallest targeted repair.
5. Reconnect/power-cycle the device to verify persistence.
6. Verify real functionality, not only the Device Manager status.

## Manual scripts

The included scripts are intentionally safe by default.

### Read-only audit

No administrator required. Does not modify the system.

```powershell
powershell -ExecutionPolicy RemoteSigned -File .\scripts\audit-windows-bluetooth.ps1
```

Save JSON for review:

```powershell
powershell -ExecutionPolicy RemoteSigned -File .\scripts\audit-windows-bluetooth.ps1 -OutputPath .\audit.json
```

### Backup before changes

Requires administrator privileges. Only creates a backup.

```powershell
powershell -ExecutionPolicy RemoteSigned -File .\scripts\backup-windows-bluetooth-state.ps1
```

The default backup location is:

```text
%USERPROFILE%\Documents\BluetoothRepairBackups\<timestamp>
```

### XInput verification

```powershell
powershell -ExecutionPolicy RemoteSigned -File .\scripts\verify-xinput.ps1
```

Watch for button/axis changes:

```powershell
powershell -ExecutionPolicy RemoteSigned -File .\scripts\verify-xinput.ps1 -WatchSeconds 10
```

Run an optional rumble test:

```powershell
powershell -ExecutionPolicy RemoteSigned -File .\scripts\verify-xinput.ps1 -RumbleSeconds 1
```

## Safety and scope

- This repository is a diagnostic playbook and a set of safe inspection utilities. It is not an automatic driver installer.
- Registry and driver changes are sensitive. Back up first and apply one change at a time.
- Never publish raw Bluetooth link keys, full registry backups, or unredacted audit output.
- `DisableAbsoluteVolume=1` is system-wide and changes how future Bluetooth headsets use hardware volume controls.
- Protected DriverDatabase keys may require a one-time SYSTEM task. Do not lower ACLs or grant broad permissions.
- Do not treat unrelated system-volume repairs (for example `SFC`/`DISM` on a dirty volume) as a Bluetooth repair step.
- Hardware faults, battery/contact failures, and damaged controllers cannot be fixed by a registry or driver playbook.

See [SECURITY.md](SECURITY.md) for reporting and redaction guidance.

## Repository layout

```text
codex-windows-bluetooth-repair/
├─ SKILL.md
├─ README.md
├─ SECURITY.md
├─ LICENSE
├─ agents/
│  └─ openai.yaml
├─ scripts/
│  ├─ audit-windows-bluetooth.ps1
│  ├─ backup-windows-bluetooth-state.ps1
│  └─ verify-xinput.ps1
├─ references/
│  ├─ driver-database-map.md
│  ├─ repair-playbook.md
│  └─ case-redacted.md
├─ docs/
│  └─ examples.md
└─ .github/
   └─ ISSUE_TEMPLATE/
      └─ device-report.yml
```

## Example audit output

The audit script prints a compact inventory of services, PnP problems, Bluetooth core nodes, DriverDatabase entries, DeviceIds mappings, audio endpoints, Xbox devices, and paired-device metadata. It intentionally avoids link keys and other secret pairing material.

Example:

```text
=== Problem Devices (present) ===
Status  Class  FriendlyName  InstanceId  Problem
...

=== DriverDatabase ===
Inf                       InfIndexExists  ActivePackage  PackageRecordExists
bth.inf                   True            ...            True
bthleenum.inf             True            ...            True
microsoft_bluetooth_a2dp  True            ...            True

=== DeviceIds Mappings ===
DeviceId                         Exists  InfValues
BTH\MS_BTHLE                     True    bthleenum.inf
BTHLE\GenericDevice              True    bthleenum.inf
BTHLEDevice\GenericATTService    True    bthleenum.inf
USB\VID_045E&PID_0B12            True    dc1-controller.inf
```

## References

- [SKILL.md](SKILL.md) — skill instructions and decision tree.
- [references/driver-database-map.md](references/driver-database-map.md) — DriverDatabase structure and common failures.
- [references/repair-playbook.md](references/repair-playbook.md) — detailed Xbox/headset repair branches.
- [references/case-redacted.md](references/case-redacted.md) — sanitized real-world case study.
- [docs/examples.md](docs/examples.md) — invocation examples and verification matrices.

## Limitations

This repository is not a universal Bluetooth driver package. The playbook is based on Microsoft-signed Windows inbox drivers and a real Windows 11 troubleshooting case. Results depend on hardware, Windows build, OEM Bluetooth adapter, controller/headset firmware, and the current driver store state.

When a repair does not survive reconnect, diagnose the persistent database and hardware mapping layers instead of repeatedly reapplying a one-off binding.

## Contributing

Issues and pull requests are welcome. Include:

- Windows version/build.
- Device model and connection type (USB, Bluetooth Classic, BLE).
- Exact PnP problem text/code.
- Redacted audit output.
- What was tested and what happened after a reconnect or power cycle.

Do not submit raw registry backups, Bluetooth link keys, unsupported driver links, or unredacted personal data.

## 中文说明

这是一个面向 Windows 10/11 的 Codex 蓝牙排障 Skill，重点处理：

- `CM_PROB_FAILED_INSTALL`、`0xC0000490` 等驱动/硬件 ID 匹配问题
- `DriverInfFiles / DriverPackages / DeviceIds` 三层驱动数据库
- Xbox 手柄 BLE、USB、XInput、Xbox Accessories 和固件问题
- 蓝牙耳机 A2DP、AVRCP 和 Windows 音量条无效
- 重连后丢失绑定、一个脚本当前有效但下次失效的问题
- 耳机重新配对后音频绑定丢失的持久化修复（A2DP/AVRCP 三层注册）

安装时把整个仓库放到：

```text
%USERPROFILE%\.codex\skills\windows-bluetooth-repair
```

然后在 Codex 中这样调用：

```text
$windows-bluetooth-repair 我的 Xbox 手柄蓝牙连上后马上断开，先只读检查。
```

脚本默认只读，涉及驱动/注册表修改前必须先备份并要求管理员确认：

```powershell
powershell -ExecutionPolicy RemoteSigned -File .\scripts\audit-windows-bluetooth.ps1
```

## License

MIT. See [LICENSE](LICENSE).
