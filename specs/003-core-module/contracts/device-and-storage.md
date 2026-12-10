# Contract: Storage, Device Permissions, and App Information

This contract covers FR-010, FR-055, FR-059–FR-062, FR-081, and SC-011 and SC-026. The decisions behind it are in [research R15–R17](../research.md#r15-storage-and-the-reinstall-wipe).

## Stores (FR-059)

| Store | Backing | Per micro app |
|-------|---------|---------------|
| `keyValueStore` | `SharedPreferencesAsync`, or a `KeyValueStore` an example registers in its `overrides` ([dependency-injection.md](dependency-injection.md#overrides)) | Limited to the micro app's `storedKeys` |
| `secureKeyValueStore` | `FlutterSecureStorage` (iOS: `KeychainAccessibility.first_unlock_this_device`; Android: `resetOnError: true`), or a `SecureKeyValueStore` an example registers in its `overrides` | Same |

Rules:

- A key the micro app didn't declare gives `Err(StorageException(type: undeclaredKey))`, with no read or write (SC-011).
- Keys are stored as declared, because the container already guarantees they are unique across micro apps and the host.
- Exceptions map onto Foundations' types, never a vendor error:
  - a missing plugin or an unsupported platform is `unavailable`;
  - otherwise the operation's own type: `unreadable`, `unwritable`, or `undeletable`.
- Each operation logs one `storage` record. A secure value is never logged (FR-027).

### Core's own keys (FR-010)

Declared in the host declarations, so the container rejects a micro app that claims them:

| Key | Store | Value |
|-----|-------|-------|
| `core.install_id` | general **and** secure | A random 128-bit id, hex-encoded |

There is no key for the session: the auth micro app keeps the identity and its tokens under its own declared secure keys. There is no key for cached flag values either: keeping them between runs is the feature flags implementation's job ([R20](../research.md#r20-feature-flags)).

### Reinstall wipe (FR-055, FR-059, SC-026)

In startup step 5, after the cross-cutting concerns start, and before any micro app initializes, and so before the auth micro app restores the session:

1. Read `core.install_id` from the general store and from the secure store.
2. If the general id is missing, or the two differ: call `deleteAll()` on the secure store, write a new id to both stores, and print `storage … secure wiped after install`.
3. If the secure store can't be read: treat it as different, as in step 2.

| Case | Result |
|------|--------|
| A normal restart | Ids match. Nothing is deleted. |
| An iOS reinstall: the keychain outlives the app, the user defaults don't | The general id is missing, so Core wipes. The app starts signed out. |
| An Android reinstall with Auto Backup | The restored secure data can't be decrypted (cleared by `resetOnError`) or was excluded from backup, so Core wipes. |
| A restore onto another device | `…ThisDeviceOnly` keychain items don't arrive, so the ids differ, and Core wipes. |
| An encrypted iOS backup restored onto the same device | Both ids come back, so the session survives. FR-059 accepts this case ([R15](../research.md#r15-storage-and-the-reinstall-wipe)). |

## Device permissions (FR-060, FR-061)

Core maps the sealed `DevicePermission` with an exhaustive `switch` that has no default branch, so a new Foundations variant breaks Core's build. `permission_handler` (`Permission.*`) and `geolocator` carry the calls.

| Foundations permission | iOS | Android |
|------------------------|-----|---------|
| `CameraDevicePermission` | `camera` | `camera` |
| `MicrophoneDevicePermission` | `microphone` | `microphone` |
| `PhotosDevicePermission(readWrite)` / `(addOnly)` | `photos` / `photosAddOnly` | `photos` (Android 13+) |
| `VideosDevicePermission` | `photos` | `videos` (Android 13+) |
| `AudioFilesDevicePermission` | `unsupported` | `audio` (Android 13+) |
| `MediaLibraryDevicePermission` | `mediaLibrary` | `unsupported` |
| `MediaLocationDevicePermission` | `unsupported` | `accessMediaLocation` |
| `StorageDevicePermission(shared)` / `(manageAll)` | `unsupported` | `storage` / `manageExternalStorage` |
| `ContactsDevicePermission` | `contacts` | `contacts` |
| `CalendarDevicePermission(full)` / `(writeOnly)` | `calendarFullAccess` / `calendarWriteOnly` | same |
| `RemindersDevicePermission` | `reminders` | `unsupported` |
| `SpeechRecognitionDevicePermission` | `speech` | `speech` (microphone) |
| `AssistantDevicePermission` | `assistant` | `unsupported` |
| `LocationDevicePermission(access, accuracy, temporaryPrecisePurposeKey)` | `locationWhenInUse`, then `locationAlways`. Accuracy through geolocator `getLocationAccuracy`, and `requestTemporaryFullAccuracy(purposeKey:)` when precise was asked for and only approximate is allowed. | `locationWhenInUse`, then `locationAlways`. Approximate is the reduced-accuracy grant. |
| `SensorsDevicePermission(whileInUse)` / `(always)` | `sensors` | `sensors` / `sensorsAlways` |
| `ActivityRecognitionDevicePermission` | `sensors` (motion) | `activityRecognition` |
| `BluetoothDevicePermission(scan / connect / advertise)` | `bluetooth` | `bluetoothScan` / `bluetoothConnect` / `bluetoothAdvertise`; below Android 12 the plugin answers for them |
| `NearbyWifiDevicesDevicePermission` | `unsupported` | `nearbyWifiDevices` |
| `LocalNetworkDevicePermission` | `unsupported` | `accessLocalNetwork` (Android 17+) |
| `NotificationsDevicePermission` | `notification` | `notification` |
| `CriticalAlertsDevicePermission` | `criticalAlerts` | `unsupported` |
| `NotificationPolicyDevicePermission` | `unsupported` | `accessNotificationPolicy` |
| `PhoneDevicePermission` | `unsupported` | `phone` |
| `SmsDevicePermission` | `unsupported` | `sms` |
| `AppTrackingDevicePermission` | `appTrackingTransparency` | `unsupported` |
| `BackgroundRefreshDevicePermission` | `backgroundRefresh` | `unsupported` |
| `IgnoreBatteryOptimizationsDevicePermission` | `unsupported` | `ignoreBatteryOptimizations` |
| `ScheduleExactAlarmDevicePermission` | `unsupported` | `scheduleExactAlarm` |
| `SystemAlertWindowDevicePermission` | `unsupported` | `systemAlertWindow` |
| `InstallPackagesDevicePermission` | `unsupported` | `requestInstallPackages` |

The table follows `permission_handler` 13.0.2 (platform interface 4.5.0). The rule stays the same: what a platform lacks reports `unsupported`, and is never requested. Core can't read the Android version without a device-information plugin, so the Android 13+ media permissions are used as they are; on Android 12 and lower a micro app asks for `StorageDevicePermission` instead.

Other behaviors:

- `status` never prompts. `request` prompts only when the system allows it, and otherwise returns the current status.
- Status mapping: `granted`, `limited`, `provisional`, `denied`, `permanentlyDenied`, and `restricted` map one to one. Any platform without the plugin, or a plugin call that fails, answers `unsupported`; a failing service check answers `notApplicable`.
- `serviceStatus`:
  - location uses `Geolocator.isLocationServiceEnabled()`;
  - Bluetooth and phone use `Permission.*.serviceStatus`;
  - every other permission is `notApplicable`.
- `openAppSettings()` is the plugin's.
- Each check or request logs one `permissions` record (FR-027).

### Stand-in (FR-061, FR-081)

```dart
/// Stand-in for device permissions, with answers the example sets.
///
/// Use this in a micro app's example to reproduce denied, restricted, and
/// similar states. Production refuses it.
final class DevicePermissionsStandIn implements DevicePermissions {
  /// Creates a permissions stand-in.
  ///
  /// Parameters:
  /// * [statusOf] - Answer for each permission's status and request.
  /// * [serviceStatusOf] - Optional answer for each service status; defaults
  ///   to `enabled` for location, Bluetooth, and phone, and `notApplicable`
  ///   for the rest.
  /// * [openAppSettingsResult] - Optional answer of [openAppSettings];
  ///   defaults to `true`.
  const DevicePermissionsStandIn({
    required DevicePermissionStatus Function(DevicePermission permission) statusOf,
    DevicePermissionServiceStatus Function(DevicePermission permission)? serviceStatusOf,
    bool openAppSettingsResult = true,
  });
}
```

Its records are marked `(stand-in)`.

## App information (FR-062)

`appName`, `version`, and `buildNumber` come from `PackageInfo.fromPlatform()`, read once in startup step 3, before the cross-cutting implementations start. `environment` is `configuration.environment`. If the platform can't answer, the three fields are empty strings, and Core logs a warning. An `AppInfo` that an example registers in its `overrides` replaces it whole ([dependency-injection.md](dependency-injection.md#overrides)).
