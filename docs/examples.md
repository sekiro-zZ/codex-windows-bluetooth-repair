# Usage Examples

## 1. Xbox controller pairs over Bluetooth but powers off

```text
$windows-bluetooth-repair My Xbox controller pairs over Bluetooth, briefly connects, and then powers off. Start with read-only checks and separate driver, firmware, battery, and XInput causes.
```

Expected workflow:

1. Run the audit script.
2. Check BTHLE/BTHBRB, the driver stack, and `DeviceIds`.
3. Verify `XInputGetState`.
4. If USB works, test the current `dc1-controller` path and firmware.
5. Test `XInputSetState` for physical rumble; do not assume an OK PnP node means input works.

## 2. Bluetooth headset is connected but has no audio

```text
$windows-bluetooth-repair My Bluetooth headset says connected, but Windows has no Stereo output endpoint. Diagnose BLE vs classic audio and inspect A2DP.
```

Expected workflow:

1. Check whether the device is connected over BLE only.
2. Check BTHBRB and `BthA2dp`.
3. Verify the `0000110B` A2DP node.
4. Verify an AudioEndpoint exists.
5. Bind AVRCP separately if media/volume control is also needed.

## 3. Windows volume slider does not change headphone volume

```text
$windows-bluetooth-repair My headset is recognized as an audio device, but the Windows volume slider does not change the volume.
```

Expected workflow:

1. Verify the selected endpoint is Stereo/A2DP, not Hands-Free/AG Audio.
2. Bind AVRCP `0000110C` and `0000110E` to the AVRCP transport driver.
3. Reconnect the headset and test.
4. If still ineffective, set `DisableAbsoluteVolume=1` after backup and reconnect.

## 4. Standalone read-only audit

```powershell
powershell -ExecutionPolicy RemoteSigned -File .\scripts\audit-windows-bluetooth.ps1
```

The output includes services, PnP problems, Bluetooth core nodes, DriverDatabase status, `DeviceIds` mappings, profile nodes, audio endpoints, and Xbox devices.

## 5. XInput and rumble verification

```powershell
powershell -ExecutionPolicy RemoteSigned -File .\scripts\verify-xinput.ps1
powershell -ExecutionPolicy RemoteSigned -File .\scripts\verify-xinput.ps1 -WatchSeconds 10
powershell -ExecutionPolicy RemoteSigned -File .\scripts\verify-xinput.ps1 -RumbleSeconds 1
```

`XInputGetState` result `0` means the controller is connected. Result `1167` means it is not connected or has gone to sleep.

## 6. Headset audio breaks again after re-pairing

```text
$windows-bluetooth-repair My Bluetooth headset works after a manual fix, but every time I unpair and re-pair it the audio disappears again.
```

Expected workflow:

1. Confirm the A2DP/AVRCP nodes were recreated by re-pairing (new instance suffix).
2. Check the three DriverDatabase layers for the A2DP source, common A2DP, and AVRCP transport packages.
3. Register missing layers and `BTHENUM` DeviceIds mappings (bare service UUIDs).
4. Unpair/re-pair once and verify all nodes return OK without manual binding.

## Verification matrix

| Layer | Proof |
|---|---|
| PnP | `Status=OK`, `Problem=CM_PROB_NONE` |
| Driver binding | Expected `DriverInfPath`, service, and stack |
| Device persistence | Device still binds after reconnect/power cycle |
| Headset re-pair | Full unpair/re-pair keeps A2DP/AVRCP nodes OK |
| Xbox input | `XInputGetState` returns `0`; button state changes |
| Xbox rumble | `XInputSetState` returns `0`; motors are felt |
| Headset audio | Stereo/A2DP endpoint exists and plays sound |
| Volume | Windows slider changes output level |
| Firmware | Xbox Accessories reports current firmware and no update |
