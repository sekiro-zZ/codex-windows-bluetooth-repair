# Windows DriverDatabase Map

Use this reference only after PnP reports `CM_PROB_FAILED_INSTALL` or `STATUS_PNP_NO_COMPAT_DRIVERS`, or after a working device loses its binding on reconnect.

## 1. The three layers

Windows PnP driver matching uses a cached database under:

```text
HKLM\SYSTEM\DriverDatabase
```

A driver is not fully available merely because its `.inf` and `.sys` files exist.

### A. DriverInfFiles

```text
HKLM\SYSTEM\DriverDatabase\DriverInfFiles\<inf-name>
```

Typical values (REG_SZ unless noted):

```text
(Default)      REG_MULTI_SZ   <package-id>
Active         REG_SZ         <package-id>
Configurations REG_MULTI_SZ   <section-name>[ ...]
```

Check the exact spelling: **`DriverInfFiles`** has two Fs. `DriverInfiles` is a typo and is ignored by Windows.

### B. DriverPackages

```text
HKLM\SYSTEM\DriverDatabase\DriverPackages\<package-id>
```

The package ID is normally `<inf-name>_amd64_<hash>`, matching a folder under:

```text
C:\Windows\System32\DriverStore\FileRepository\<inf-name>_amd64_<hash>
```

A healthy package normally contains:

```text
(Default)      REG_SZ         <inf-name>
Version        REG_BINARY     48-byte metadata blob
Provider       REG_SZ         Microsoft / vendor
SignerScore    REG_DWORD
FileSize       REG_DWORD
StatusFlags    REG_DWORD
Configurations\<section>
Descriptors\<enumerator>\<hardware-id>
Strings
```

`Configurations\<section>` commonly contains `Service`, `ConfigScope`, `ConfigFlags`, and optional `UpperFilters`, `LowerFilters`, `IncludedInfs`, or `ShimIds`.

`Descriptors\<enumerator>\<id>` contains:

```text
Configuration  REG_SZ  <section>
Manufacturer   REG_SZ  <string token or vendor>
Description    REG_SZ  <string token>
```

### C. DeviceIds

```text
HKLM\SYSTEM\DriverDatabase\DeviceIds\<enumerator>\<hardware-id>
```

Typical value:

```text
<inf-name>  REG_BINARY  01 FF 00 00
```

The value name is the INF filename; the binary value carries the driver rank/source metadata.

A package can be present in `DriverInfFiles` and `DriverPackages` yet still never match a device if its `DeviceIds` mapping is missing. Always check this third layer when a new device arrival has `Driver Name: null`.

## 2. Core GUIDs and services used in Bluetooth repairs

| Component | Class GUID | Typical service |
|---|---|---|
| Bluetooth class | `{e0cbf06c-cd8b-4647-bb8a-263b43f0f974}` | `BthEnum`, `BthLEEnum`, `BthA2dp`, `BthPort` |
| System class | `{4d36e97d-e325-11ce-bfc1-08002be10318}` | `UmPass`, `dc1-controller` (Xbox USB class separate) |
| Xbox composite class | `{05f5cfe2-4733-4950-a6bb-07aad01a3a84}` | `dc1-controller`, `xb1usb` |
| HID class | `{745a17a0-74d3-11d0-b6fe-00a0c90f57da}` | `xinputhid`, `mshidumdf` |
| MEDIA (audio endpoint) class | `{4d36e96c-e325-11ce-bfc1-08002be10318}` | `BthA2dp` (A2DP render endpoint) |

## 3. Bluetooth BLE mappings

For a healthy BLE controller stack, verify mappings similar to these:

```text
DeviceIds\BTH\MS_BTHLE                         -> bthleenum.inf
DeviceIds\BTHLE\GenericDevice                 -> bthleenum.inf
DeviceIds\BTHLEDevice\{00001800-...}          -> bthleenum.inf
DeviceIds\BTHLEDevice\{00001801-...}          -> bthleenum.inf
DeviceIds\BTHLEDevice\{0000180A-...}          -> bthleenum.inf
DeviceIds\BTHLEDevice\{00001813-...}          -> bthleenum.inf
DeviceIds\BTHLEDevice\GenericATTService       -> bthleenum.inf
```

Keep HID-over-GATT `00001812` on `xinputhid.inf`, not on the generic ATT driver.

For Xbox USB, verify:

```text
DeviceIds\USB\VID_045E&PID_0B12  -> dc1-controller.inf
DeviceIds\USB\MS_COMP_XGIP10      -> dc1-controller.inf
```

For classic Bluetooth headset audio, verify:

```text
DeviceIds\BTHENUM\{0000110B-0000-1000-8000-00805F9B34FB} -> microsoft_bluetooth_a2dp_src.inf
DeviceIds\BTHENUM\{0000110C-0000-1000-8000-00805F9B34FB} -> microsoft_bluetooth_avrcptransport.inf
DeviceIds\BTHENUM\{0000110E-0000-1000-8000-00805F9B34FB} -> microsoft_bluetooth_avrcptransport.inf
```

The key is the bare service UUID; the per-device instance suffix (`_VID&..._PID&...`) is not part of the `DeviceIds` key. `microsoft_bluetooth_a2dp_src.inf` includes `microsoft_bluetooth_a2dp.inf` via `IncludedInfs`; both packages need full registration.

## 4. Common failure patterns

- Missing `DriverInfFiles`, `DriverPackages`, or `DeviceIds` for an inbox INF.
- A misspelled `DriverInfiles` branch containing the real values; Windows ignores it.
- Only a class/device key written, with no persistent package registration; the next reconnect rebuilds the node and loses the binding.
- `DriverInfPath` is correct but the stack is empty or `Service` is missing.
- Old vendor/legacy package outranks a current inbox package.
- `00001812` HID service accidentally overwritten by a generic ATT package.
- `ConfigFlags` left non-zero after a failed install.
- Protected `DriverPackages`/`DeviceIds` keys return Access Denied even from an elevated administrator token.
- Re-pairing a classic headset recreates its `BTHENUM` nodes; one-off A2DP/AVRCP bindings vanish unless the packages and `DeviceIds` mappings are registered.
- `SetValue` throws a RegistryValueKind mismatch when MultiString receives `Object[]` instead of `[string[]]`, or Binary receives an array that is not `[byte[]]`.

## 5. Protected-key rule

`DriverPackages` and `DeviceIds` are often writable only by SYSTEM/TrustedInstaller. When absolutely necessary:

1. Back up the relevant registry subtree.
2. Use a one-time scheduled task running as SYSTEM to add or repair only the intended entries.
3. Remove the task immediately after completion.
4. Verify with read-only registry reads and PnP rescans.
5. Do not lower ACLs or grant broad permissions.

Do not install unsigned third-party copies of inbox drivers to work around this. Never create a self-signed catalog or disable code integrity for a Microsoft inbox INF.

## 6. PowerShell registry-write pitfalls

- `SetValue` requires the exact type for the kind: `[string]` for String, `[string[]]` for MultiString, `[byte[]]` for Binary, `[int]` for DWord. An `Object[]` fails with a RegistryValueKind mismatch even if every element is correct.
- Array concatenation with `+` and pipeline output produce `Object[]`. Cast the final result: `[byte[]]@(...)` or `[string[]]@($value)`.
- PowerShell variables are case-insensitive: a parameter `$Json` and a local `$json` are the same variable. Use distinct names.

## 7. Read-only verification commands

```powershell
pnputil /enum-devices /instanceid '<instance-id>'
pnputil /enum-devices /instanceid '<instance-id>' /properties
Get-PnpDeviceProperty -InstanceId '<instance-id>'
Get-CimInstance Win32_SystemDriver | Where-Object Name -match 'Bth|Xbox|XInput|UmPass'
```

Inspect `DEVPKEY_Device_ProblemCode`, `DEVPKEY_Device_ProblemStatus`, `DEVPKEY_Device_Service`, `DEVPKEY_Device_DriverInfPath`, and `DEVPKEY_Device_Stack`.

After a repair, test a reconnect or power cycle. A result that works only until the next arrival is not persistent.
