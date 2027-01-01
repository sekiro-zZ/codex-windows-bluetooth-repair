# Sanitized Case Study: Xbox Wireless Controller and A2DP/AVRCP Headset on Windows 11

This is a sanitized, generalized account of the real troubleshooting session that produced this skill. MAC addresses, device instance IDs, account names, local paths, and raw logs have been removed.

## Devices

- Xbox Wireless Controller over BLE and USB (`VID_045E`, `PID_0B12`).
- A consumer Bluetooth stereo headset with both BLE and classic Bluetooth profiles.
- Intel Wireless Bluetooth radio.

## Symptoms

1. The Xbox controller paired but either failed to create a usable XInput child or powered off shortly after connecting.
2. Xbox Accessories did not detect the controller over USB.
3. The Bluetooth headset appeared connected but initially did not produce an audio endpoint.
4. After audio was restored, the Windows volume slider did not change headphone volume.

## What was found

### 1. Driver files existed, but the PnP bindings did not

The Bluetooth core nodes reported `CM_PROB_FAILED_INSTALL`. Their status field was `STATUS_PNP_NO_COMPAT_DRIVERS` (`0xC0000490`). The INF and service files existed, but the three DriverDatabase layers were incomplete or inconsistent:

- `DriverInfFiles`
- `DriverPackages`
- `DeviceIds`

A manual binding could make a device work briefly, but a reconnect recreated the node and lost the binding. The missing persistence was in `DeviceIds` and the package index.

### 2. BLE connection was not headphone audio

The headset connected through a BLE node, but the classic Bluetooth enumerator was not bound. The audio path required classic Bluetooth and A2DP, specifically an Audio Sink service on the headset and a working A2DP source driver on the computer.

Binding the classic enumerator, the A2DP source profile, and the media node produced a Stereo audio endpoint. AVRCP was separate and remained unbound.

### 3. Xbox BLE services were not interchangeable

The Xbox BLE parent needed `bthleenum.inf` / `BthLEEnum.Device`. Generic ATT services needed `AttGenericService` / `UmPass`. The HID-over-GATT service `00001812` needed `xinputhid.inf`.

A generic ATT installation that matched `00001812` could silently replace the XInput HID driver. The correct solution was to keep the generic ATT services separate and rebind `00001812` to `xinputhid.inf`.

### 4. Xbox Service and GameInput were damaged

The `XboxService` (GameInput) service exited with an interface error. Repairing Microsoft GameInput with the official redistributable and restarting `XboxGipSvc`/`xboxgip` was required before Xbox Accessories could enumerate the controller.

### 5. The old Xbox USB driver masked the current inbox driver

The controller initially used a legacy 2014 `xb1usb.inf` package. Windows 11's current inbox `dc1-controller.inf` matched the controller hardware ID but was not selected.

The successful path was to:

1. Back up the old `xb1usb.inf` package.
2. Remove the legacy package.
3. Force the current `dc1-controller.inf`.
4. Ensure `Service=dc1-controller` and the correct `UpperFilters`/`DeviceIds` mapping.
5. Verify the stack contained `xboxgip -> dc1-controller -> USB`.

After this, Xbox Accessories was able to detect the controller and update firmware.

### 6. Firmware update failed once, then succeeded

The first firmware update stopped around 88% and left the controller temporarily without an XInput child. A hard reset, a different reliable data cable/port, and the new USB driver allowed the update to finish. The app then reported the newer firmware and “no updates available.”

### 7. Headphone volume required both AVRCP and local volume control

The AVRCP nodes `0000110C` and `0000110E` were unbound and the AVRCP transport service was stopped. Binding them enabled media/volume control, but the Windows volume slider still did not change the headset volume.

The final fix was to set:

```text
HKLM\SYSTEM\CurrentControlSet\Services\BTHPORT\Parameters\DisableAbsoluteVolume = 1
```

This makes Windows adjust PCM volume locally instead of relying on the headset's absolute-volume implementation. After reconnecting the headset, the Windows slider worked.

### 8. Re-pairing kept breaking the headset until the profiles were registered persistently

After the first successful repair, unpairing and re-pairing the headset broke audio again. Re-pairing deletes and recreates the `BTHENUM` service nodes, and the earlier fix had only written per-device bindings.

The persistent fix registered all three DriverDatabase layers for the A2DP source package, its included common A2DP package, and the AVRCP transport package, and added `DeviceIds` mappings keyed by the bare service UUIDs (`0000110B`, `0000110C`, `0000110E`) under `BTHENUM`. Two PowerShell type bugs had to be fixed along the way: byte-array concatenation must be cast to `[byte[]]`, and MultiString values must be `[string[]]`, not `Object[]`.

After registration, the A2DP node landed in the MEDIA class, the render endpoint became active, and a full unpair/re-pair cycle no longer removed the bindings.

## Final verification

- Bluetooth controller PnP nodes: `OK`, `CM_PROB_NONE`.
- `XInputGetState(0)` returned success.
- `XInputSetState` returned success and both motors were physically felt.
- Headset Stereo endpoint appeared; A2DP and AVRCP services were running.
- USB controller stack used `dc1-controller.inf`.
- Firmware update completed in Xbox Accessories.
- Windows volume slider changed headphone output.
- A full unpair/re-pair of the headset no longer removes the A2DP/AVRCP bindings.

## Lesson

The decisive fix was not one registry key. It was the complete chain: files, package records, hardware ID mappings, per-device bindings, profile drivers, services, firmware, and actual functional verification. A repair that works only until the next reconnect is incomplete.
