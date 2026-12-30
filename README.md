# Perch 0.6.5

A native SwiftUI and AppKit notch utility for Apple Silicon MacBooks on macOS 26. The overlay expands downward from the display edge.

![Home dashboard with simulated activity data](docs/Home.png)

## Quick start

With Apple Command Line Tools and the macOS 26 SDK installed, run these commands from the repository root. The build writes a sibling app in the parent directory.

```sh
./build.sh
open ../Perch.app
```

Open the sibling Perch.app on an Apple Silicon Mac running macOS 26. Keep it at a stable location. This is a local ad-hoc signed development build. Rebuilding can reset macOS permissions. Launch at login depends on macOS registering the app and may require approval in System Settings.

Hover to expand a compact rectangle flush to the top of the screen with rounded bottom corners. At rest, the overlay is transparent over the actual camera cutout unless an activity is visible. Leaving its outline starts the same 260 ms motion back to the closed notch immediately. Click the notch for Home. Right-click the notch and choose Perch Settings → Status menus. Allow Accessibility for opening existing menus. Allow Screen Recording for original artwork at native size and reversible hiding. macOS may require quitting and reopening Perch after permission changes. If requested, use the sibling Perch.app in System Settings → Privacy & Security.

![Hover layout with sample symbols](docs/Hover.png)

Perch displays proxies for visible menu items on the built-in display. The clock and battery stay where they are. With both permissions, Perch places noninteractive background panels over matched icons. The system still owns the originals and opens menus from the original positions. Disable the Status menus toggle or quit Perch to remove those panels. Screen captures of the status strip are in memory only. Perch watches for new and repositioned items every half second and on app launches and exits. It refreshes icon artwork on hover and every eight seconds. Without screen recording, Perch leaves the originals visible and shows a permission action. Hover uses native artwork only. Run `defaults read local.ashvin.Perch MenuDiagnostics` for the latest menu counts. Capture status is checked only after Accessibility is granted. No global menu bar preferences are changed.

The four tabs are Home, Files, Pins and Clipboard. Home includes playback and timer controls. Click the timer readout for a custom timer or Pomodoro. Right-click for Settings or Quit. Click the pin to keep the panel open across outside clicks. Escape dismisses. Drag files onto the notch to open Files. References survive restarts in shelf.json. Removing one leaves the original file untouched.

Use my location requests macOS permission, then sends coordinates rounded to 0.1 degree to Open-Meteo. Weather shows the next five hourly forecasts. The monthly calendar highlights today without accessing events. Settings → Allow Focus status asks macOS for shared silencing status. If unavailable, the moon stays hidden. The stopwatch button starts or stops and resets. Pomodoro alternates 25 and 5 minutes until reset. Timers and history are session-only.

The included BSD-3-Clause helper comes from https://github.com/ungive/mediaremote-adapter at 9e9dcbe4f05e322a35e818c256b3e960c3a74f28. See Vendor/LICENSE. The local Perl process uses an undocumented macOS framework. System updates can affect player integration. The volume control hides for unsupported output devices.

History is opt-in. Allow pasteboard access in System Settings if prompted. Pause skips new copies. Clear removes retained history but leaves the system pasteboard intact. The app checks roughly every 400 ms so very rapid copies may be missed. Exclusion uses the active app at sampling time. Some apps omit privacy markers. Pause before copying secrets. Shortcuts run with their own permissions and may read data independently. No clipboard entries are intentionally persisted by Perch.

Edit ~/Library/Application Support/Perch/settings.json or use Settings. The app checks for changes every three seconds. Keep the v2 schema and unique UUIDs. Invalid edits retain the last loaded configuration. Make a backup before editing. For a reset, quit and rename the JSON.

## Build and test

Quit Perch first. Run ./build.sh from this directory. This runs standalone Swift checks and rebuilds ../Perch.app with the macOS 26 SDK, avoiding a local swift-package dynamic linker mismatch. The first compilation can take a minute. No package downloads. The media adapter is compiled from vendored source. For an interactive window test run ../Perch.app/Contents/MacOS/Perch --smoke in a logged-in session with the built-in screen active. This briefly opens the panel, tests a unique private pasteboard, then exits. It skips real settings and capture timers.

See docs/Dynamic-Island.md for the activity inventory and docs/Perch.md for the original design. Check real pin launches and Shortcut behavior with a harmless shortcut of your choice. Verify clipboard permissions, lock, display switching, full-screen apps, login, idle resource use and drag interactions before relying on this build.
