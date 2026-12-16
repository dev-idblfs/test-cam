# Scalp Scope

A Flutter app for the inspected ST301 USB microscope: connect it, view live video, and tap **Capture** to save a JPEG to the device's photo library. No login, backend, network uploads, video recording, or subscriptions.

## Hardware findings

The connected microscope was inspected on this Mac on 30 November 2026:

| Property | Observed value |
| --- | --- |
| USB name | ST301 |
| Vendor / product ID | `05e3:f12b` (1507 / 61739) |
| USB video interfaces | Class 14, subclasses 1 and 2: UVC control and streaming |
| Connection | USB 2.0, 480 Mbit/s bus link; this is not the video bitrate |
| macOS AVFoundation discovery | External video device named ST301, connected |
| Reported image sizes | 160 × 120, 320 × 240, 640 × 480 |
| Reported frame rates | 5, 10, 15, 20, 25 and approximately 30 fps |
| Mac live stream check | 60 received frames at 640 × 480 in approximately 2.66 seconds, including startup |
| Current USB configuration | Two UVC video interfaces; no USB network interface exposed |

The format probe enumerates supported modes. A separate live stream diagnostic successfully received 60 frames from ST301 on this Mac without saving or transmitting images. This verifies Mac USB video delivery, not phone compatibility or phone capture/save. The short check includes startup and is not a sustained frame-rate benchmark. There is no verified resolution above 640 × 480. Android requests the plugin's 480p preset. The iPad bridge attaches the camera before checking supported session presets and prefers VGA, with lower-resolution fallbacks. Actual delivered frame rate depends on hardware and lighting.

Run the read-only Mac probe with:

```sh
swift tools/probe_microscope.swift
```

To verify actual video delivery without saving images (macOS may request camera permission):

```sh
swift tools/check_microscope_stream.swift
```

The initial iPad build incorrectly selected 720p while the session was empty. A physical ST301 comparison reproduced the cause on Mac: the empty session accepted 720p, then rejected the camera input; VGA accepted the input. The corrected shared native configuration restores adaptive quality before attaching the camera, then chooses a preset supported by the attached device.

To check the production native configuration on a Mac with ST301 attached:

```sh
swiftc -parse-as-library packages/external_camera_ios/ios/external_camera_ios/Sources/external_camera_ios/MicroscopeCaptureSession.swift tools/verify_microscope_session.swift -o /tmp/verify-microscope-session
/tmp/verify-microscope-session
```

The regression check deliberately starts with the old 720p setting, calls the same helper used by the iPad plugin, and verifies VGA video delivery. It compiles successfully; its most recent execution could not test frames because the microscope was no longer attached to the Mac.

## Platform compatibility

- **Android:** requires USB host / OTG support, a data-capable adapter/cable and adequate USB power. The app selects only the observed ST301 USB ID so it does not open unrelated USB peripherals. The OS asks for Camera permission and permission to access the microscope. On attachment, Android can offer to open the app. Once inside the app, connection starts automatically.
- **iPad:** the native bridge uses AVFoundation external-camera discovery on iPadOS 17 or later. A compatible USB-C iPad and sufficient power are required. It polls for attachment every two seconds while foregrounded and never falls back to the built-in camera.
- **iPhone:** this app reports direct USB microscope access as unsupported. USB-C does not by itself expose a UVC camera through Apple's public capture APIs. A generic Android USB driver cannot be ported to iPhone to bypass this restriction. The requested iPhone functionality is therefore **not implemented**. Confirm the exact phone model and the vendor's store listing before choosing a different device or a vendor-supported transport.

Apple reference: [Support external cameras in your iPadOS app](https://developer.apple.com/videos/play/wwdc2023/10106/).

## Molnt reference app

The supplied [Molnt App Store listing](https://apps.apple.com/in/app/molnt/id6738034239) describes connecting microscopes and electronic eyepieces through **Wi-Fi**. It also labels the app as designed for iPad and not verified for macOS. Being installable on an Apple silicon Mac does not establish that its camera connection works there.

This listing does not provide Molnt's source code or document its video protocol. Its iPhone availability does not establish direct USB UVC support. The user reports that the Android app connects automatically after a permission/discovery prompt with the microscope connected by USB-C. Inspection of the current ST301 USB configuration finds only UVC control and streaming interfaces, with no USB network interface; actual USB video delivery was also verified on this Mac. A network-related app prompt alone does not identify the video transport, and its exact purpose in Molnt remains unverified. The custom app therefore uses USB UVC for this device. Other hardware modes, including any potential Wi-Fi capability, have not been established. No Wi-Fi camera transport has been implemented in this codebase.

## Development and running

This project was generated and checked with **Flutter 3.50.0 / Dart 3.14.0**. It uses the current separate Material UI package. Dependencies are locked in [pubspec.lock](./pubspec.lock).

```sh
flutter pub get
flutter analyze
flutter test
flutter devices
flutter run -d <physical-device-id>
```

### Android

Install the Android SDK and tools, accept the SDK licenses and enable USB debugging on a physical Android phone. Check `flutter doctor -v`. An emulator cannot validate a physically attached microscope's UVC path.

```sh
flutter build apk --debug
```

For a phone with one USB-C port, use wireless ADB/debugging to run or observe the app while the microscope occupies the port, or install the APK before connecting the microscope. Enable OTG in phone settings if the model requires it. A powered USB hub may be needed if the LEDs or camera exceed the phone's power budget.

### iPad

Install full Xcode and select its developer directory, complete Xcode's first launch, and configure a signing team and bundle identifier in the Runner project. The local external-camera plugin includes both CocoaPods and Swift Package Manager configuration; Flutter may use CocoaPods for dependencies without SPM support. CocoaPods is already installed on the inspected Mac.

```sh
flutter build ios --debug --no-codesign
flutter run -d <physical-ipad-id>
```

An iPad simulator cannot validate the physical USB camera.

## Saving and permissions

Captures first go to an app temporary file, then to the system photo library through `gal`. Android saves into public Pictures; iPad saves into Photos. The app reports success only after the library write succeeds, then removes its temporary file. A failed save is retained during the current app session and the same button becomes **Save again**; reconnecting the microscope is unnecessary for that retry. Failed temporary captures are not a permanent archive and can be removed by the OS. On iPad the app requests add-only Photos access. No photo-library browsing permission is requested on modern platforms.

Preview is stopped when the app is backgrounded and reopened on return. Capture is disabled until the camera is ready and while a save is running. A retry is available for declined camera/USB permissions and stream failures.

## Physical Snap button

Hardware capture events now call the same capture-and-save command as the on-screen Capture button. Events are ignored while disconnected, backgrounded, busy saving, or retaining a failed save. A short debounce prevents repeated events from generating duplicate photos; Android also tracks press/release so holding Snap does not repeatedly capture.

- **Android:** subscribes to the UVC library's camera-button callback for snapshot button/interface 1, with state 1 for press and 0 for release. This is the direct USB event path. It still needs verification with ST301 on a physical Android phone; no Android build was produced on this Mac.
- **iPadOS 17.2+:** subscribes to Apple's public `AVCaptureEventInteraction` while a live preview is visible and capture is available. This receives OS-recognized capture events, including the device's volume buttons. Only completed events trigger a photo. It does **not** expose a raw UVC interrupt/button callback. Whether iPadOS forwards ST301's physical Snap press through this API is unverified, and this implementation must not be treated as confirmed ST301 Snap support on iPad. If the OS does not forward that event, the generic public capture API cannot read the camera's USB-only button signal directly.

The native diagnostics record `system_capture_event` when the iPad delivers such an event, without storing camera images. To test ST301 specifically, connect it to the iPad with live preview running, press and release its Snap button once, check whether one photo saves, then reconnect the iPad to retrieve diagnostics if necessary. The on-screen button remains available regardless of hardware-button compatibility.

The hardware-event update passed static analysis and all 16 tests, compiled as a standalone iOS release, and was installed and launched on the physical iPad. Live diagnostics confirm ST301 frames at 640 × 480 on that build. The user tested both the microscope's Snap button and the iPad volume-button control and reported no capture. The original log contains camera start/frame events but no `system_capture_event`; those results do not establish that the original system-event registration worked, so they cannot alone prove that iPadOS never forwards Snap.

A subsequent standalone release moves `AVCaptureEventInteraction` from the embedded preview onto the active Flutter view controller, retries registration until the view is attached, and acknowledges successful native enablement instead of silently caching it. It was built, installed, and launched successfully; live diagnostics now confirm `hardware_handler_state` with `requested`, `enabled`, `attachedToWindow`, and `sessionRunning` all true alongside ST301 frames. This confirms registration/readiness, **not** working Snap capture. A repeat three-way test of on-screen Capture, iPad Volume Down, and microscope Snap is pending. Unit tests of shared capture dispatch do not validate either physical event path.

The inspected iPad uses an A16 chip. Apple's alternate [USBDriverKit](https://developer.apple.com/documentation/usbdriverkit) route is restricted to M-series iPads, so it is not a drop-in raw-USB workaround for this device. Even on supported hardware, a custom driver would require additional entitlements and device-driver engineering; it is not implemented here.

Apple reference: [AVCaptureEventInteraction](https://developer.apple.com/documentation/avkit/avcaptureeventinteraction).

## Source layout

- [Camera sources](./lib/data/) implement the Android UVC transport and Apple method-channel transport.
- [Photo repository](./lib/data/photo_repository.dart) owns photo-library writes and temporary-file cleanup.
- [View model](./lib/ui/camera_view_model.dart) manages capture, save retry and lifecycle ordering.
- [Screen](./lib/ui/camera_screen.dart) renders the preview and capture button.
- [iPad plugin](./packages/external_camera_ios/) provides external-only AVFoundation preview and JPEG encoding from recent video frames. It does not claim sensor still-photo resolution above the video stream.

## Verification and remaining work

Completed here:

- USB interface inspection and AVFoundation camera/format discovery on the connected ST301.
- Actual Mac USB video delivery: 60 frames received at 640 × 480 in approximately 2.66 seconds, with no image files saved or transmitted. Current USB interfaces expose UVC video and no networking interface.
- Flutter static analysis.
- Native iOS device compilation and automatic development signing succeeded with Xcode 27.2 on 1 December 2026. The signed app is generated under `build/ios/iphoneos/Runner.app`.
- A signed standalone release build was successfully installed on the physical iPad (A16). `codesign --verify --deep --strict` passes and the provisioning profile includes that iPad. The user subsequently confirmed app launch through a screenshot, which exposed the unsupported 720p camera setup failure. The corrected 14.9 MB standalone release was then built, installed, and successfully launched on the iPad using Apple's device tools. Corrected iPad camera streaming and saving still require physical verification with the microscope connected.
- Sixteen unit/widget tests covering capture gating, duplicate presses, save permission failures, save retries after unplugging, failed writes, lifecycle ordering, disposal during capture, hardware Snap dispatch, press/release filtering, foreground/busy/pending-save guards, and layout at small phone, landscape phone and tablet sizes with enlarged text.
- Swift syntax parsing and CocoaPods specification Ruby syntax checking; the external-camera bridge subsequently passed native iOS compilation too.

Blocked on this Mac:

- Android compilation: Android SDK is not installed.
- iPad camera test: Developer Mode, installation, and corrected standalone release launch are confirmed on the physical iPad (A16), running iPadOS 27.2.1. Disconnect the Mac and plug the microscope into the iPad to verify live preview and photo saving. The release app runs without a debugger connection. If deployment after reconnecting reports that pairing is required, `xcrun devicectl manage pair --device <ipad-id>` restored the existing developer connection successfully without resetting the device.
- Mobile camera verification: UVC streaming, real permission dialogs, JPEG fidelity, hotplug/reconnect and actual gallery persistence must still be checked on physical hardware after installation. No Android phone is connected.

For troubleshooting the corrected iPad build, it keeps up to 20 camera setup, first-frame, hardware-handler-state, received capture-event, capture-request and JPEG-encoding events in `Library/Application Support/camera-diagnostics.json` inside its app data container. This file contains camera configuration/error metadata only, with no images. It can be retrieved after reconnecting the iPad using `xcrun devicectl device copy from --device <ipad-id> --domain-type appDataContainer --domain-identifier com.inzapp.scalpScope --source 'Library/Application Support/camera-diagnostics.json' --destination /tmp/scalp-camera-diagnostics.json`.

Before treating this as a working release, complete physical-device installation and test connect → live preview → capture → gallery on each supported device. Also test denied permissions, unplugging during capture, repeated reconnection, background/foreground and power limits. Android release signing currently retains Flutter's development default and must be configured for distribution. A signed iOS development app has been built; no APK, exported IPA or store release was produced here.
