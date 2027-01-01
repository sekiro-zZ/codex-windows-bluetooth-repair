# Bluetooth Controller and Headset Repair Playbook

This is a decision tree. Do not apply every branch to every device.

## 0. Baseline evidence to collect

```powershell
pnputil /enum-devices /connected /class Bluetooth
Get-PnpDevice -Class Bluetooth -PresentOnly
Get-PnpDevice | Where-Object { $_.Status -ne 'OK' -or $_.Problem -notin @('', 'CM_PROB_NONE') }
Get-CimInstance Win32_SystemDriver |
  Where-Object Name -match 'Bth|Xbox|XInput|UmPass'
```

For an Xbox controller, also run `scripts/verify-xinput.ps1`.

Interpret:

- `CM_PROB_FAILED_INSTALL` / Problem 28: install did not complete.
- `0xC0000490`: `STATUS_PNP_NO_COMPAT_DRIVERS`.
- `0xE0000228`: no compatible driver selected.
- `0xE000022F`: often signature/catalog validation or incompatible INF import.
- `Status=Started` can still be meaningless if `Class`/`DriverInfPath`/`Service` are missing.

## 1. PnP install failure: check files, database, then binding

1. Verify the actual INF and service binary exist.
2. Verify the INF contains the device's hardware/compatible ID.
3. Check all three DriverDatabase layers described in `driver-database-map.md`.
4. Check the device key's `ClassGUID`, `Driver`, `Mfg`, `Service`, `ConfigFlags`, and `UpperFilters`/`LowerFilters`.
5. Apply the smallest missing layer.
6. Rescan or reconnect. If the device is re-created and the binding disappears, the package is not persistently indexed; fix `DeviceIds` and the INF index instead of repeating a one-off binding.

Never handwrite a full `DriverPackages` record unless the exact structure and version data are known. Prefer official inbox packages and test on a current device.

## 2. Xbox BLE branch

Expected components:

```text
BTH\MS_BTHLE
  -> bthleenum.inf
  -> BthLEEnum.NT
  -> service BthLEEnum

BTHLE\GenericDevice
  -> bthleenum.inf
  -> BthLEEnum.Device.NT

BTHLEDevice\{00001800/1801/180A/180F/vendor}
  -> bthleenum.inf
  -> AttGenericService.NT
  -> included umpass.inf
  -> service UmPass

BTHLEDevice\{00001812}
  -> xinputhid.inf
  -> service mshidumdf / HID class
```

Procedure:

1. Check `BTH\MS_BTHLE`, `BTH\MS_BTHBRB`, `BTH\MS_RFCOMM`, and Intel/vendor Bluetooth radio.
2. Confirm `bthleenum.inf` exists and is correctly indexed for `BTH\MS_BTHLE` and `BTHLE\GenericDevice`.
3. Bind the BLE parent to `bthleenum.inf` and verify `BTH\MS_BTHLE` is `OK`.
4. Bind only the non-HID ATT services to `AttGenericService`/`UmPass`.
5. Keep `00001812` on `xinputhid.inf`; if it was overwritten, rebind it to its exact hardware ID.
6. Power-cycle the controller and verify the BLE parent, ATT nodes, and HID/XInput child all reappear as `OK`.

Do not equate a paired BLE node with working input. Require `XInputGetState` to return `0` and a button change to be visible.

## 3. Classic Bluetooth headset / A2DP branch

Typical headset audio services:

```text
0000110B  A2DP audio sink on the remote headset
0000110C  AVRCP Target
0000110E  AVRCP Controller / Transport
0000111E  Hands-Free Audio Gateway (optional)
```

Expected bindings:

```text
BTH\MS_BTHBRB
  -> bth.inf / BthEnum

BTHENUM\{0000110B-0000-1000-8000-00805F9B34FB}
  -> microsoft_bluetooth_a2dp_src.inf / BthA2dp
  -> MEDIA class
```

Check:

- `BthA2dp` service is Running when audio is active.
- `BTHENUM\{0000110B...}` has a real `Class`/`MEDIA`/`Driver`/`Service` binding.
- Windows exposes an `AudioEndpoint` named as the Stereo headphone.
- BLE `BTHLE\Dev_...` is not sufficient for headphone audio.

If the headset can be selected in Settings but no sound exists, inspect the A2DP node before changing audio formats.

### Persistence: survive unpair/re-pair

Unpairing a classic headset deletes its `BTHENUM` service nodes; re-pairing recreates them from the DriverDatabase. A one-off per-device binding is lost at that point. Register all three layers (see `driver-database-map.md`) for:

```text
microsoft_bluetooth_a2dp.inf            common package, included by the source INF
microsoft_bluetooth_a2dp_src.inf        A2DP source, MEDIA class
microsoft_bluetooth_avrcptransport.inf  AVRCP, needed for volume
```

`DeviceIds` keys use the bare service UUID under `BTHENUM`, without the per-device `_VID&..._PID&...` instance suffix:

```text
DeviceIds\BTHENUM\{0000110B-0000-1000-8000-00805F9B34FB} -> microsoft_bluetooth_a2dp_src.inf
DeviceIds\BTHENUM\{0000110C-0000-1000-8000-00805F9B34FB} -> microsoft_bluetooth_avrcptransport.inf
DeviceIds\BTHENUM\{0000110E-0000-1000-8000-00805F9B34FB} -> microsoft_bluetooth_avrcptransport.inf
```

The source package's configuration lists `IncludedInfs = microsoft_bluetooth_a2dp.inf`; register that common package too, or the MEDIA endpoint installation fails. Discover the actual package IDs (`<inf>_amd64_<hash>`) from `DriverStore\FileRepository` on the target machine; do not copy hashes from another computer.

Verify after registration:

- The `0000110B` node lands in the MEDIA class `{4d36e96c-e325-11ce-bfc1-08002be10318}` on `microsoft_bluetooth_a2dp_src.inf`.
- The render endpoint exists and its MMDevices state is `1` (active).
- Unpair and re-pair once: all nodes must return `OK` without any manual binding.

## 4. Bluetooth volume branch

Expected bindings:

```text
BTHENUM\{0000110C...} -> microsoft_bluetooth_avrcptransport.inf
BTHENUM\{0000110E...} -> microsoft_bluetooth_avrcptransport.inf
service: Microsoft_Bluetooth_AvrcpTransport
```

Steps:

1. Check that the AVRCP nodes have a class and driver binding, not just `BthEnum`.
2. Bind both AVRCP nodes to `microsoft_bluetooth_avrcptransport.inf`.
3. Start `Microsoft_Bluetooth_AvrcpTransport` and reconnect the headset.
4. If volume still does not change, set:

```text
HKLM\SYSTEM\CurrentControlSet\Services\BTHPORT\Parameters\DisableAbsoluteVolume = 1 (REG_DWORD)
```

5. Disable/re-enable Bluetooth or power-cycle the headset.
6. Select the Stereo/A2DP endpoint rather than Hands-Free/AG Audio.

If volume works but breaks again after re-pairing, the AVRCP bindings were one-off. Apply the same persistent three-layer registration for `microsoft_bluetooth_avrcptransport.inf` (section 3).

`DisableAbsoluteVolume` is system-wide. It makes Windows adjust local PCM gain and can stop some headset volume buttons from synchronizing with Windows. State this tradeoff and keep a backup so the user can revert.

## 5. Xbox USB / Xbox Accessories branch

Dependencies:

```text
XboxService  -> Xbox Input Service / GameInput
XboxGipSvc  -> Xbox Accessory Management Service
xboxgip      -> Xbox Game Input Protocol Driver
xinputhid    -> XInput HID child
dc1-controller -> current inbox Xbox USB controller driver
xb1usb       -> legacy 2014 driver (do not force if a current package exists)
```

Procedure:

1. Verify XboxService and XboxGipSvc states; check `xboxgip` and `dc1-controller`.
2. Confirm the USB device instance uses `dc1-controller.inf`.
3. Confirm the device stack contains `xboxgip` and `dc1-controller` and includes an HID/XInput child.
4. Check `DeviceIds\USB\VID_045E&PID_0B12 -> dc1-controller.inf`.
5. If XboxService is broken, repair Microsoft GameInput with the official `GameInputRedist.msi` and restart it.
6. If an old `xb1usb.inf` package exists, back it up and remove it only after preparing the current `dc1-controller.inf` replacement and rollback.
7. Open Xbox Accessories after the driver stack is active; update firmware over a reliable USB cable and native USB port.

Important: a forced driver switch can make the controller report `DriverInfPath=dc1-controller.inf` while `Service` is missing. Verify the device stack, not just the driver path.

## 6. Xbox connection / power-off branch

If USB XInput works but Bluetooth connects briefly then powers off:

1. Verify firmware is current in Xbox Accessories.
2. Verify fresh batteries and battery contacts; test with a second pair or USB power.
3. Test `XInputSetState` directly for rumble and user input.
4. Verify the BLE parent's `BthLEEnum` binding survives reconnect.
5. If all software checks pass and it still powers off in Bluetooth mode with new batteries and current firmware, classify as controller power/Bluetooth hardware rather than continuing registry changes.

## 7. Verification matrix

| Layer | Read-only proof |
|---|---|
| PnP | Node `Status=OK`, `Problem=CM_PROB_NONE` |
| Driver binding | `DriverInfPath`, `Service`, and stack contain expected components |
| Xbox BLE | `XInputGetState(0)` returns `0`; button/axis values respond |
| Rumble | `XInputSetState(0, ...)` returns `0` and motors vibrate |
| Headphone | A2DP node + Stereo AudioEndpoint exist; audio plays |
| Volume | Windows slider changes output level |
| Firmware | Xbox Accessories reports current firmware and no update |
| Persistence | Power cycle/reconnect does not return to `CM_PROB_FAILED_INSTALL` |

## 8. Rollback and stopping rules

- Keep timestamped registry and driver backups.
- Stop if a new change makes a previously working layer fail; restore the last known working state before continuing.
- Do not stack multiple untested changes.
- Do not write to protected DriverDatabase keys as a normal user; require explicit elevation and a one-time SYSTEM mechanism if truly necessary.
- Do not format or repair the boot volume as part of Bluetooth troubleshooting unless the user separately requests system-volume repair.
