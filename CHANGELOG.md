# Changelog

## 0.2.0 - 2027-01-01

- Documented persistent classic-headset repair: three-layer DriverDatabase registration for `microsoft_bluetooth_a2dp.inf`, `microsoft_bluetooth_a2dp_src.inf`, and `microsoft_bluetooth_avrcptransport.inf`.
- Added `BTHENUM` bare-service-UUID `DeviceIds` mappings and the MEDIA class GUID.
- Added PowerShell registry-write pitfalls (MultiString/Binary type casts, case-insensitive variable collisions).
- Extended the case study with the re-pairing failure and its persistent fix.
- Verification now requires a full unpair/re-pair cycle for headsets with previously lost bindings.

## 0.1.0 - 2026-12-31

- Initial public release of `windows-bluetooth-repair`.
- Added read-only Bluetooth/PnP/DriverDatabase/audio/Xbox audit.
- Added administrator-only registry and PnP state backup helper.
- Added XInput input and optional rumble verification helper.
- Added DriverDatabase, Xbox BLE/USB, A2DP/AVRCP, absolute-volume, firmware, and persistence playbooks.
- Added a sanitized case study and issue-report template.
