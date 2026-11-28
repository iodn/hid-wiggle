# HIDWiggle - Android USB HID Mouse Jiggler

<a href="https://github.com/iodn/hid-wiggle/releases">
<img src="assets/images/logo.png" width="160" alt="HIDWiggle icon" align="left" style="border: solid 1px #ddd;"/>
</a>
<div>
<h3 style="font-size: 2.2rem; letter-spacing: 1px;">HIDWiggle - Android USB HID Mouse Jiggler</h3>
<p style="font-size: 1.15rem; font-weight: 500;"><strong>Open-source USB HID mouse jiggler for rooted Android devices with Linux ConfigFS support</strong><br><strong>HIDWiggle</strong> turns a supported Android device into a real USB mouse gadget and sends subtle pointer movement to keep a connected host awake. It includes configurable motion patterns, scheduling windows, USB identity settings, live diagnostics, and logs for controlled, local-first use.</p>

<div align="center">

  [![GitHub License](https://img.shields.io/github/license/iodn/hid-wiggle)](LICENSE)
  [![Issues](https://img.shields.io/github/issues/iodn/hid-wiggle.svg)](https://github.com/iodn/hid-wiggle/issues)
  [![Pull Requests](https://img.shields.io/github/issues-pr/iodn/hid-wiggle.svg)](https://github.com/iodn/hid-wiggle/pulls)
  [![Android Version](https://img.shields.io/badge/Android-Rooted%20device-green.svg)](https://www.android.com)
  [![Root Required](https://img.shields.io/badge/Root-Required-red.svg)](#requirements)

  <div style="display:flex; align-items:center; gap:12px; flex-wrap:wrap; justify-content:center;">
    <a href="https://github.com/iodn/hid-wiggle/releases" style="display:inline-flex; align-items:center;">
      <img src="assets/images/get-it-on-github.png" alt="GitHub Releases" style="display:block; height:100px; width:auto;">
    </a>
  </div>
</div>

## Overview

- Real USB HID mouse emulation:
  - Uses Linux USB Gadget and ConfigFS to expose the Android device as a mouse to the connected host.
- Human-like movement engine:
  - Micro wiggle, random drift, square, figure-eight, and pulse patterns with configurable interval, amplitude, jitter, randomness, and human-like variation.
- Practical scheduling:
  - Time windows, auto-stop, and pause rules for screen-off, charging, and low-battery states.
- USB identity controls:
  - Configure VID/PID, manufacturer, product, serial number, and max power; includes a USB ID lookup database.
- Diagnostics and logs:
  - Root, UDC, ConfigFS, active gadget state, HID writer readiness, and native log streams for troubleshooting.

Note: HIDWiggle requires root and a physical Android device whose kernel supports USB gadget mode through ConfigFS. Emulators cannot validate USB HID behavior.

## Features

- Mouse Jiggler Dashboard
  - Start and stop HID mouse movement from a focused control surface.
  - See active state, root status, USB gadget readiness, and movement status at a glance.
  - Keeps operation local: no accounts, no tracking, no ads.

- Movement Modes
  - Built-in patterns: micro, random drift, square, figure-eight, and pulse.
  - Tune interval, amplitude, randomness, jitter, and human-like behavior.
  - Preview movement behavior before running it against a host.
  - Choose horizontal or vertical orientation. Vertical rotates the complete path without flattening the selected pattern. Preview and live movement share the same geometry and timing rules. Older one-way settings are treated as orientations rather than continuous drift toward an edge.
  - Large movements are split into signed HID reports without losing distance. Stop cancels pending chunks; output failures are shown and retried with backoff.
  - Movement is paced into small reports rather than sent as an immediate burst. Discrete strokes ease in/out; continuous curves keep moving through their waypoints. Large strokes take longer when needed to keep report sizes and speed bounded.
  - Micro-wiggle pairs return to their relative anchor, square uses rounded corners, drift changes heading gradually, figure-eight uses finer curve samples, and pulse has stationary pauses. These are smoother generated patterns, not a guarantee of human-equivalent movement; host pointer acceleration and USB latency still affect the result.
  - Tuning saves when a slider gesture finishes. Selecting the current pattern keeps its custom settings; browsing another pattern does not apply it automatically.

- Scheduler
  - Define allowed time windows by day and time.
  - Optional auto-stop duration.
  - Pause rules for screen off, charging, and low battery.

- USB Gadget Identity
  - Configure VID/PID and USB string descriptors.
  - Set manufacturer, product, serial number, and max power.
  - Search embedded `usb.ids` data to inspect vendor/product identifiers.

- Test Mode
  - Enable the mouse gadget without automatic movement.
  - Send manual left/right/up/down movement, button clicks, and scroll reports.
  - Useful for validating host enumeration and HID report delivery.

- Diagnostics & Logs
  - Inspect root availability, ConfigFS paths, UDC status, bound gadgets, and HID device nodes.
  - Stream native backend logs from the Kotlin service layer.
  - Copy diagnostics for issue reports or device compatibility notes.


## Requirements

- Rooted Android device with a working `su` implementation.
- Linux USB Gadget and ConfigFS support in the device kernel.
- A UDC exposed under `/sys/class/udc`.
- ConfigFS mounted under `/sys/kernel/config/usb_gadget` or `/config/usb_gadget`.
- HID gadget support that can create device nodes such as `/dev/hidg*`.
- A physical USB data connection to the host. Charge-only cables will not work.

## Installation

1. Download the latest APK from Releases:

  <a href="https://github.com/iodn/hid-wiggle/releases" style="display:inline-flex;">
    <img src="assets/images/get-it-on-github.png" alt="GitHub Releases" style="display:block; height:28px; width:auto;">
  </a>

2. Install the application:
   - Enable installation from unknown sources if needed.
   - Grant root when prompted by your root manager.

3. Launch and configure:
   - Open HIDWiggle.
   - Confirm root and USB gadget readiness on the dashboard.
   - Review USB identity settings if the host requires specific descriptors.
   - Use Test Mode first to validate that the host sees the Android device as a mouse.

## Usage

### Running the Mouse Jiggler

1. Connect the Android device to the target host with a data-capable USB cable.
2. Open HIDWiggle and verify that root and USB gadget support are available.
3. Pick a movement mode and adjust interval/amplitude as needed.
4. Start movement from the dashboard.
5. Stop movement from the app when finished, or use Panic Stop if the gadget needs a quick unbind.

### Scheduling Movement

1. Open Scheduler.
2. Add or edit allowed time windows.
3. Configure auto-stop and pause rules.
4. Save the schedule and start the jiggler when the device is connected to the host.

When a saved time window pauses a running session, **Run now** bypasses only that
window until the session stops. **Use schedule** returns to normal scheduling.
Screen, charging, battery, manual-control, and auto-stop rules still apply.

### Testing HID Reports

1. Open Test Mode.
2. Enable the mouse gadget.
3. Send directional movement, click, and scroll reports.
4. Check Logs and Diagnostics if the host does not respond.

## Screenshots

  <img width="180" height="400" alt="HIDWiggle app screenshot 1" src="fastlane/metadata/android/en-US/images/phoneScreenshots/1.png" />
  <img width="180" height="400" alt="HIDWiggle app screenshot 2" src="fastlane/metadata/android/en-US/images/phoneScreenshots/2.png" />
  <img width="180" height="400" alt="HIDWiggle app screenshot 3" src="fastlane/metadata/android/en-US/images/phoneScreenshots/3.png" />
  <img width="180" height="400" alt="HIDWiggle app screenshot 4" src="fastlane/metadata/android/en-US/images/phoneScreenshots/4.png" />
  <img width="180" height="400" alt="HIDWiggle app screenshot 5" src="fastlane/metadata/android/en-US/images/phoneScreenshots/5.png" />
  <img width="180" height="400" alt="HIDWiggle app screenshot 6" src="fastlane/metadata/android/en-US/images/phoneScreenshots/6.png" />
  <img width="180" height="400" alt="HIDWiggle app screenshot 7" src="fastlane/metadata/android/en-US/images/phoneScreenshots/7.png" />
  <img width="180" height="400" alt="HIDWiggle app screenshot 8" src="fastlane/metadata/android/en-US/images/phoneScreenshots/8.png" />
  <img width="180" height="400" alt="HIDWiggle app screenshot 9" src="fastlane/metadata/android/en-US/images/phoneScreenshots/9.png" />

## Build and Run

Prerequisites:

- Flutter 3.50.1, pinned to commit `ae9b586f34a8443573f82ef57c3bf914a908cbf7`
- Android SDK configured for Flutter
- A rooted physical Android device for runtime validation

Steps:

```bash
flutter pub get --enforce-lockfile
python3 tools/build_usbids_db.py
flutter run
```

Release builds:

- Current release: **1.0.3+3**, Git tag `v1.0.3`.
- Builds and GitHub uploads are performed locally. The GitHub workflow is manual-only and checks metadata without compiling APKs; pushes and tags do not start CI.
- Use `flutter build apk --release --split-per-abi --no-tree-shake-icons` with the pinned SDK and committed lockfile.
- Keep the same version code on every ABI split, verify each APK's embedded version and signing certificate, then publish the existing ABI-specific asset names with SHA-256 checksums.
- The historical GitHub releases use an Android Debug-named signing certificate (SHA-256 `bb1475ed0f2c4610df81d60d7c09f6afb1e229252fa95273b81e56386a53d892`). Preserve that identity for existing installations; do not generate a new signing key during a release. Moving to a dedicated release key needs a separate migration plan.
- The Flutter pin remains in `.github/workflows/release.yml` for source-build tooling. F-Droid builds from Git tags and uses its own signing identity; publishing a GitHub release does not guarantee F-Droid acceptance or publication.

## Troubleshooting

- Root check fails:
  - Verify Magisk/SU policy and grant root to HIDWiggle.
- No UDC found:
  - Confirm `/sys/class/udc` contains a controller and the device supports USB device mode.
- Host does not see a mouse:
  - Use a data cable, try another USB port, and validate descriptors in USB identity settings.
- `/dev/hidg*` is missing:
  - The kernel or ROM may not include the HID gadget function.
- Gadget remains bound after a failure:
  - Use Panic Stop, then reconnect USB if needed.

## Security Notes

- HIDWiggle changes how the Android device presents itself over USB while active.
- Root access and ConfigFS writes can affect ADB, charging behavior, and other USB gadget functions.
- Use it only on systems you own or are authorized to test.

## Contributing

Contributions are welcome. If you add movement patterns, scheduling behavior, or backend gadget changes, please include matching UI validation, diagnostics, and focused tests where practical.

## License

This project is licensed under the GNU GPLv3 License. See [LICENSE](LICENSE).

## Adaptive USB Sessions

Activation selects a strategy from the actual USB controller and kernel capabilities,
not the phone's brand. This follows TapDucky's Qualcomm `msm_hsusb`, MediaTek
shared-gadget, and capability-verified Exynos/DWC3 paths.

- Save Android's USB baseline durably before changing ConfigFS.
- Validate HID descriptor bytes and discover device nodes from each function's allocation.
- Preserve Android's stock functions and USB identity on shared-gadget controllers.
- Restore and verify the baseline before reporting a session disabled.
- Keep failed recovery metadata for retry; never replay a previous boot's bindings.
- Refuse ambiguous controller ownership instead of unbinding another app's gadget.

Each enable operation captures the current Android USB configuration, not a fixed
default. Disable verifies that saved configuration, including stock function links,
USB descriptors, power settings, and controller binding. Recovery failures retain
the same snapshot for retry rather than replacing it with the modified session.

Kernel gadget support, root permissions, available endpoints, and vendor USB HAL
behavior still determine compatibility. This does not guarantee every rooted phone.
On shared controllers, custom VID/PID settings do not replace Android's stock identity.
Disable older builds before upgrading. An active legacy session without a recovery
journal is not automatically rewritten; restore Android USB or reboot first.

Native regression tests: run `./gradlew :app:testDebugUnitTest` from `android/`.
These checks do not replace physical host-side keyboard/mouse testing.

## App Updates

Open **Settings > App updates** to check this app's stable GitHub releases and
download the APK matching your device. Downloads are checked against GitHub's
SHA-256 digest, package name, version, and installed signing certificate before
Android asks you to confirm installation. Stop the USB session before updating.

Update notifications are optional and off by default. Enabling them schedules
network-connected checks approximately once a day; tapping a notification opens
App updates. Android may defer background checks, and notifications must also be
allowed in Android settings.

F-Droid installations should be updated through F-Droid. GitHub APKs signed with
a different key are rejected; the updater never uninstalls the app or bypasses
Android's installation confirmation.

Release assets must retain the existing `hidwiggle-<ABI>-release.apk` names
for `arm64-v8a`, `armeabi-v7a`, and `x86_64`, and include GitHub's SHA-256 digest.

## Support

If you encounter issues or have device compatibility notes, open an issue on the GitHub repository.

## More Apps by KaijinLab

| App                                                               | What it does                                                                 |
| ----------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| **[IR Blaster](https://github.com/iodn/android-ir-blaster)**      | Control and test infrared functionality for compatible devices.              |
| **[USBDevInfo](https://github.com/iodn/android-usb-device-info)** | Inspect USB device details and behavior to understand what's connected.      |
| **[GadgetFS](https://github.com/iodn/gadgetfs)**                  | Manage rooted Android USB gadget roles with ConfigFS.                        |
| **[TapDucky](https://github.com/iodn/tap-ducky)**                 | Run controlled DuckyScript HID workflows on supported rooted devices.        |
| **[HIDWiggle](https://github.com/iodn/hid-wiggle)**               | Keep a connected host awake with Android-powered USB HID mouse movement.     |
| **[AKTune](https://github.com/iodn/android-kernel-tweaker)**      | Adaptive Android kernel auto-tuner for CPU/GPU/scheduler/memory/I/O.         |
