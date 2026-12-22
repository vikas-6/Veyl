<p align="center">
  <img src="Sources/Brand.xcassets/VeylMark.appiconset/Mark-256.png" width="112" alt="Veyl app icon">
</p>
<h1 align="center">Veyl for Mac</h1>
<p align="center">
  <strong>Choose which apps ask for authentication on your Mac.</strong><br>
  Lock apps from the menu bar and unlock with Touch ID or a separate Veyl password.
</p>
<p align="center">
  <img alt="macOS 13 or later" src="https://img.shields.io/badge/macOS-13%2B-262629?style=flat-square&amp;logo=apple">
  <img alt="MIT License" src="https://img.shields.io/badge/License-MIT-236849?style=flat-square">
  <img alt="Works offline" src="https://img.shields.io/badge/Works_offline-323237?style=flat-square">
</p>

<p align="center">
  <a href="https://github.com/vikas-6/Veyl/releases/download/v1.4.0/Veyl-Apple-Silicon.dmg"><img src="docs/assets/Apple-Silicon.png" width="270" alt="Download Veyl for Apple Silicon Macs"></a>
  &nbsp;
  <a href="https://github.com/vikas-6/Veyl/releases/download/v1.4.0/Veyl-Intel.dmg"><img src="docs/assets/Intel.png" width="270" alt="Download Veyl for Intel Macs"></a>
</p>
<p align="center">
  <a href="https://github.com/vikas-6/Veyl/releases">Release notes</a> ·
  <a href="https://github.com/vikas-6/Veyl/releases/download/v1.4.0/SHA256SUMS.txt">Checksums</a> ·
  <a href="PRIVACY.md">Privacy</a> ·
  <a href="https://github.com/vikas-6/Veyl/issues">Support</a>
</p>

<p align="center"><img src="docs/assets/Overview.png" width="880" alt="Veyl overview with three protected apps and immediate relocking"></p>

**v1.4.0 preview** · These downloads are ad-hoc signed. Apple has not notarized them, so Gatekeeper may block launch. You can also [build from source](#build-from-source).

## Get started

1. Open **Apple menu → About This Mac**. Choose **Apple Silicon** for an Apple M-series chip or **Intel** for an Intel processor.
2. Open the downloaded DMG, drag **Veyl** into **Applications**, then eject the disk image.
3. Launch Veyl from Applications. Click the lock in your menu bar and choose **Add Apps**.
4. Select an app, switch away, then return to check the lock. Enable **Open at login** in Settings to start Veyl when you sign in.

## What Veyl does

| Feature | How it works |
| --- | --- |
| App locks | Pick apps individually. Veyl asks macOS to hide their windows when you switch away. |
| Mac authentication | Use Touch ID or your Mac password. Apple Watch is optional on supported setups. |
| Separate password | Choose a numeric PIN of at least four digits or a password of at least eight characters. A longer password is harder to guess. |
| Password-only mode | Require the Veyl password for protected apps, settings and quitting from the menu. There is no in-app recovery in this mode. |
| Automatic locking | Choose a grace period for returning to an app and an idle timeout. Sleep and screen lock end active sessions. |
| Menu bar controls | See the protected app count, lock everything now or authenticate to pause protection. |
| Notification privacy | Review the apps you protect and open the macOS notification settings from Veyl. |

### Keep messages out of banners

Open **Veyl → Settings → Notification privacy**. Expand **Protected apps**, then choose **Open Notifications…**. Select each app in System Settings and set **Show previews → Never**. If the shortcut opens the wrong pane, choose Notifications in the sidebar.

This setting stays in effect after you unlock an app. Veyl cannot read or change another app’s notification settings. To stop alerts entirely, turn off **Allow notifications** for that app.

### What a lock protects

Veyl helps keep casual glances away from open windows on a shared screen. A grace period skips the next prompt if you return quickly. Windows are still asked to hide immediately.

Veyl reacts after activation. Content can flash briefly, an app can refuse to hide, and thumbnails, files or notifications may remain visible. Quitting Veyl stops monitoring. Someone with access to your macOS account can change its settings. Use separate Mac accounts when people need separate access to files.

## Build from source

Use a Mac with Xcode, the macOS 26 SDK or newer, and Python 3. The app runs on macOS 13 or later. No external Swift packages are required.

```sh
git clone https://github.com/vikas-6/Veyl.git
cd Veyl
./build.sh
./test.sh
open build/Build/Products/Release/Veyl.app
```

The build script checks both architectures, the local signature and embedded paths. Run the interface tests in a signed-in desktop session.

## Find your way around

- [Guardian](Sources/Protection/Guardian.swift) follows app switches and coordinates authentication. [Policy](Sources/Protection/Policy.swift) handles session expiry and hide retries.
- [WindowGuard](Sources/Protection/WindowGuard.swift) covers windows while macOS hides them. [Unlock](Sources/Authentication/Unlock.swift) presents the authentication panel.
- [Dashboard](Sources/Interface/Dashboard.swift) hosts the overview and app list. [SettingsView](Sources/Interface/SettingsView.swift) groups app preferences. [NotificationPrivacy](Sources/Interface/NotificationPrivacy.swift) explains the manual preview controls.
- [AppPassword](Sources/Authentication/AppPassword.swift) creates and verifies the Keychain record. [Coordinator](Sources/App/Coordinator.swift) connects the menu bar to the app.
- [Tests](Tests) contains policy and interface checks. [Tools](Tools) contains packaging and artwork utilities.

## Contributing

Read the [contributor guide](CONTRIBUTING.md) before opening a pull request. For release builds and checksum verification, see [Releasing](RELEASING.md). Keep private data out of screenshots and issue reports.

## License

Veyl is open source under the [MIT License](LICENSE). Copyright © 2026 Vikas Kumar.
