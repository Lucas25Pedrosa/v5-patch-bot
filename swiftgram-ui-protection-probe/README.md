# Swiftgram UI Protection Probe (experimental)

An isolated **diagnostic** dylib for Swiftgram 13.1.2 on iOS arm64. This probe does **not** modify the Swiftgram Pro state or remove anti-tamper checks. Its purpose is to record *which UIKit window or view controller* is presented, and *which view receives touches*, when an additional dylib triggers the `Unauthorized Modifications` alert.

## Runtime log
- Writes to the application's sandbox at `Documents/SwiftgramUIProtectionProbe.log`.
- Also outputs tagged lines beginning with `[SWP]` to NSLog/device console.
- Captures: UIKit window visibility, window level, root and presented controller classes, initial touch-recipient **class names** and short call stacks for presentation.
- Does **not** collect chat text, Telegram content, passwords, network tokens, touch coordinates, or messages.
- Logs for the first 120 seconds and the first 30 touch beginnings, to limit overhead.

## Viewing the log in Files

The log is now saved as `Documents/SwiftgramUIProtectionProbe.log` in the application's sandbox. Enable the **Documents / Files sharing** option when signing the **test IPA in Feather**. That option must expose the app's Documents directory to the Files app; the usual Info.plist flags are `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace`.

After launching the app, check **Files → On My iPhone → Swiftgram → SwiftgramUIProtectionProbe.log** (the folder may be displayed under the app's alternate name). A missing file can mean the probe never loaded, even if file sharing is enabled.

## Tests
1. Inject the standalone `SwiftgramUIProtectionProbe.dylib` into the **test IPA**, preserving the ModClientPatch and the current V5 baseline. The probe itself is an additional dylib and can intentionally trigger the protection.
2. Launch the app, allow the alert to appear, tap a few times where the Swiftgram navigation would normally be, then close the app.
3. Retrieve the log from the app sandbox (if file access is available) or the device console; look for `PRESENT`, `SET_ROOT`, `MAKE_KEY`, `WINDOWS` and `TOUCH_BEGIN`.
4. Compare window level, visible root/presented controller and touch recipient between baseline and alerted launches.

**Important:** the probe installs runtime observation hooks on UIKit, which may itself cause the app protection to fire. It is not suitable for production. Avoid using it with personal chats or sharing logs containing other diagnostics without inspecting them.

## Build
This repository compiles the probe with Theos using the independent workflow `.github/workflows/swiftgram-ui-protection-probe.yml`, and uploads an artifact containing the dylib and its SHA-256.

No files in the IPA injector, V5 postprocessor, or other probes need to be changed.
