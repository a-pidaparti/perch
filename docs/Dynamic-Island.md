# Perch 0.2 · Closed notch and iPhone 17 Pro comparison

The iPhone 17 Pro calls this area the Dynamic Island. It combines ongoing Live Activities with short system alerts. Apple lets app developers publish new activities, so a fixed list of every app or event would be incomplete. The following inventory covers the documented interaction categories and common examples.

## At rest and in use

Apple’s [iPhone guide](https://support.apple.com/guide/iphone/view-live-activities-in-the-dynamic-island-iph28f50d10d/ios) describes touch-and-hold for detail, swiping to collapse, and moving between two activities. The [Live Activities design guide](https://developer.apple.com/design/human-interface-guidelines/live-activities) distinguishes compact content around the camera, a minimal presentation for concurrent activities, and an expanded presentation for interaction.

Perch uses a 60 ms hover to widen slightly without revealing controls. Click always opens Home. Timer, music, and Focus can coexist. Perch also reserves room for a stopwatch and Shortcuts it runs. The idle silhouette follows the camera, without a wall clock or battery percentage. Clipboard events stay silent. This is a Mac interaction design, with no iPhone pairing required.

| iPhone activity or alert | Perch 0.2 and possible next steps |
|---|---|
| Now Playing and playback controls | Shows artwork and animated activity bars while macOS reports playback. Home and Music offer previous, play/pause and next. Player support varies. Bars indicate activity, not measured audio levels. |
| Timers and stopwatch | Perch’s own countdown, Pomodoro and stopwatch. No Clock app synchronization. |
| Focus changes and silent mode | An ongoing moon when [Focus status](https://developer.apple.com/documentation/intents/infocusstatus) is shared. A missing moon can also mean unavailable status. Mac output mute is a separate state. |
| Shortcuts | Tracks the lifetime of Shortcuts launched from Perch. Other Shortcuts are outside this scope. |
| Calls, call duration, FaceTime, SharePlay | Future integration would require a supported call or session provider. Microphone activity alone cannot establish that a call is happening. |
| Maps directions, ride arrival, deliveries, flights, sports and other app activities | Need individual data providers or app integrations. [macOS Tahoe](https://support.apple.com/en-tm/122868) can show iPhone Live Activities in the system menu bar. Perch does not read that menu or import other apps’ activity streams. |
| Voice Memos, screen recording, camera and microphone privacy indicators | Future recording integrations should report only verified sessions. macOS remains the source for privacy warnings. |
| AirDrop, AirPlay, Personal Hotspot and transfers | The Files shelf stores local references. It does not track transfer or sharing sessions. |
| Charging, low battery, AirPods, accessories and connection changes | Potential opt-in Mac device events. Left off to preserve a quiet idle state. |
| Apple Pay, Face ID, Watch unlock, car keys, NFC, Find My, SIM, airplane mode, cellular service, flashlight | Device-specific or system-managed events. Perch does not simulate authentication, financial confirmations, or phone hardware. |

Additional references include the [system alert inventory](https://www.macrumors.com/how-to/use-dynamic-island-iPhone-14-pro/), [ActivityKit documentation](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities), [Notchy interactive demo](https://notchy.dev/#demos) and [Home layout presets](https://notchy.dev/help/home-editor/).
