# Security and Privacy

This repository contains Windows troubleshooting procedures and PowerShell inspection scripts. It is intended for diagnostics and carefully verified repairs, not unattended mass modifications.

## Never publish

- Bluetooth link keys, IRKs, LTKs, or raw `BTHPORT\Parameters\Keys` exports.
- Full registry hives or raw backups containing personal device names/data.
- A user's Windows account name, local paths, serial numbers, or unredacted audit reports.
- Unverified driver binaries, modified signed INFs, or third-party "universal" Bluetooth drivers.

## Safe reporting

When opening an issue, include:

- Windows version and build.
- Device model and connection type.
- Redacted PnP status and problem codes.
- Relevant entries from `audit-windows-bluetooth.ps1`.
- Steps already taken and whether the behavior persisted after a reconnect.

Remove MAC addresses, instance IDs that contain personal identifiers, and local file paths before posting.

## Privilege boundary

The audit and XInput scripts are read-only. The backup script requests administrator privileges only to export registry state. DriverDatabase, device-binding, driver-package, and service changes require an elevated shell and a backup. No script should bypass UAC or change ACLs silently.

If you discover a security issue in one of the scripts, please open a private GitHub security advisory rather than posting exploit details publicly.