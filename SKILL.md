---
name: windows-bluetooth-repair
description: Diagnose and repair Windows Bluetooth controllers and audio headsets safely, including missing or inconsistent PnP driver registrations, BLE/classic enumerator failures, Xbox controller XInput/BLE/USB issues, Bluetooth A2DP/AVRCP audio and volume problems, and firmware or Xbox Accessories recognition failures. Use when a Bluetooth device pairs but does not work, shows CM_PROB_FAILED_INSTALL or STATUS_PNP_NO_COMPAT_DRIVERS, loses bindings after reconnecting or re-pairing, appears connected without audio or working volume, or an Xbox controller disconnects, powers off, or is not detected by Xbox Accessories.
---

# Windows Bluetooth Repair

Diagnose Windows Bluetooth controller and audio-headset failures with a read-only-first workflow. Treat driver files, DriverDatabase registration, per-device binding, profile drivers, services, and firmware as separate layers; do not assume one registry value or one re-pair fixes the problem.

## Safety and Scope

- Start with read-only diagnostics. Run `scripts/audit-windows-bluetooth.ps1` before changing anything.
- Use only Microsoft inbox/signed drivers unless the user explicitly requests another vendor package.
- Back up the relevant registry keys before a write. Never print Bluetooth link keys or other secret pairing material.
- Require an elevated shell for registry, driver, service, or PnP changes. Never bypass UAC or sanitize protected ACLs silently.
- Do not hardcode a MAC address, instance ID, computer path, or driver package name when the same result can be discovered from PnP.
- Make one focused change at a time, then rescan, reconnect, or restart the affected device and verify the result.
- Do not apply `DisableAbsoluteVolume` blindly; use it only for confirmed Bluetooth absolute-volume incompatibility and document its global effect.
- For protected `DriverPackages` or `DeviceIds` keys, use a one-time SYSTEM task only when necessary, remove the task afterward, and preserve a backup.
- Do not treat `SFC`/`DISM` results on a dirty system volume as a Bluetooth repair step. Report system-health findings separately and keep the device repair scope explicit.

## Workflow

### 1. Identify the failure layer

Run the read-only audit and classify the symptom:

1. **No compatible driver / failed install**
   - Check PnP `Status`, `Problem`, and `ProblemStatus`.
   - Common values: `CM_PROB_FAILED_INSTALL (28)`, `0xC0000490 STATUS_PNP_NO_COMPAT_DRIVERS`, `0xE0000228`, and `0xE000022F`.
   - Check that the actual driver file and INF exist before concluding a driver is missing.

2. **BLE controller works only intermittently**
   - Check `BTH\MS_BTHLE`, `BTHLE\GenericDevice`, and `BTH\MS_BTHBRB`.
   - Check `bthleenum.inf`, `AttGenericService`, `UmPass`, `xinputhid.inf`, and `hidbthle.inf`.
   - Re-pairing can recreate BLE nodes. Verify the result after a power cycle, not just immediately after applying a binding.

3. **Bluetooth headset is connected but is not audio**
   - Treat BLE data connection as distinct from classic Bluetooth audio.
   - Check `BTH\MS_BTHBRB`, `BTHENUM\{0000110B-...}`, `BthA2dp`, and whether an `AudioEndpoint` exists.
   - Keep the `00001812` HID-over-GATT service on `xinputhid.inf`; do not overwrite it with a generic ATT driver.
   - Re-pairing recreates BTHENUM nodes and wipes one-off bindings. If audio breaks after re-pairing, register the A2DP/AVRCP packages in all three DriverDatabase layers (playbook section 3).

4. **Headphone volume slider has no effect**
   - Check AVRCP nodes `0000110C` and `0000110E` and the `Microsoft_Bluetooth_AvrcpTransport` driver.
   - Inspect `BTHPORT\Parameters\DisableAbsoluteVolume`.
   - Verify which endpoint is selected; prefer the Stereo/A2DP output endpoint over Hands-Free/AG Audio for music.

5. **Xbox works over USB but Xbox Accessories cannot see it**
   - Check `XboxService`, `XboxGipSvc`, `xboxgip`, `dc1-controller`, and the USB controller stack.
   - Prefer the current `dc1-controller.inf` over old `xb1usb.inf` (oem265).
   - Verify `DeviceIds\USB\VID_045E&PID_0B12` points to `dc1-controller.inf`.

6. **Controller powers off shortly after connecting**
   - First verify the driver binding and `XInputGetState`.
   - Test USB power, fresh batteries, battery contacts, and firmware update.
   - Do not keep changing drivers if USB and firmware both work; classify remaining symptoms as power/hardware or application settings.

### 2. Inspect the DriverDatabase as three layers

Use `references/driver-database-map.md` for detailed structure. Verify all three layers:

- `HKLM\SYSTEM\DriverDatabase\DriverInfFiles\<inf-name>`: default package list, `Active`, `Configurations`.
- `HKLM\SYSTEM\DriverDatabase\DriverPackages\<package-id>`: version/provider, configurations, descriptors, strings.
- `HKLM\SYSTEM\DriverDatabase\DeviceIds\<enumerator>\<id>`: mapping from hardware/compatible ID to the INF.

Do not create a key named `DriverInfiles`. The correct name is `DriverInfFiles` (two Fs). If a manual entry does not change PnP behavior, inspect the exact key spelling and the `DeviceIds` mapping before adding more registry data.

### 3. Choose the relevant branch

Read only the references needed for the symptom:

- Bluetooth driver database and PnP binding: `references/driver-database-map.md`.
- Xbox BLE, Xbox USB, firmware, A2DP/AVRCP, volume, and verification: `references/repair-playbook.md`.
- This computer's complete case and timeline: `references/case-2026-12-31.md`.

Use the scripts in this order:

```powershell
# Read-only inventory (safe first step)
powershell -ExecutionPolicy Bypass -File .\scripts\audit-windows-bluetooth.ps1

# Optional read-only input/rumble verification
powershell -ExecutionPolicy Bypass -File .\scripts\verify-xinput.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\verify-xinput.ps1 -WatchSeconds 10
powershell -ExecutionPolicy Bypass -File .\scripts\verify-xinput.ps1 -RumbleSeconds 1

# Administrator-only backup before repairs
powershell -ExecutionPolicy Bypass -File .\scripts\backup-windows-bluetooth-state.ps1
```

### 4. Verify before declaring success

- Confirm the target PnP nodes are `OK` with `CM_PROB_NONE`.
- Confirm the correct driver stack, INF path, service, and hardware ID mapping.
- Test the actual user function:
  - BLE controller: `XInputGetState` returns success and button changes are visible.
  - Rumble: `XInputSetState` returns success and the motors are felt.
  - Headphone: audio plays through the Stereo endpoint and the Windows slider changes volume.
  - Firmware: Xbox Accessories reports the new firmware and no available update.
- Reconnect the device or power-cycle it once to verify persistence.
- For a headset whose bindings were previously lost, verify a full unpair/re-pair cycle, not only a reconnect.
- If a repair does not survive reconnect, diagnose `DeviceIds` and package registration; do not keep re-running a one-off binding.

## Bundled Resources

- `scripts/audit-windows-bluetooth.ps1` — safe read-only inventory of Bluetooth, Xbox, driver database, and audio endpoints.
- `scripts/backup-windows-bluetooth-state.ps1` — administrator backup of relevant registry and PnP state; it does not modify drivers.
- `scripts/verify-xinput.ps1` — read-only XInput snapshot; optional watch and rumble test.
- `references/driver-database-map.md` — DriverDatabase structure, common defects, and verification rules.
- `references/repair-playbook.md` — detailed decision tree for Xbox BLE/USB, A2DP/AVRCP, volume, firmware, and persistence.
- `references/case-redacted.md` — a sanitized real-world case study that produced this skill.

## Non-Negotiable Traps

- A BLE connection is not headphone audio; require A2DP and an audio endpoint.
- Classic A2DP/AVRCP profiles need the same three-layer DriverDatabase registration as BLE; a one-off binding does not survive re-pairing.
- A generic `AttGenericService` binding must not replace the `00001812` HID/XInput service.
- `0000110C`/`0000110E` are AVRCP volume/media nodes; bind them to `microsoft_bluetooth_avrcptransport.inf`.
- `DisableAbsoluteVolume=1` is system-wide and changes how future Bluetooth headsets use their hardware volume buttons.
- Old `xb1usb.inf` can mask current `dc1-controller.inf`; back up and remove the old package only after confirming the replacement and having a rollback.
- Never hand-edit the protected DriverDatabase without a backup and a validated target ID.
