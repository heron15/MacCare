<div align="center">

<img src="docs/images/icon.png" width="112" alt="MacCare icon">

# MacCare

**See what your Mac is doing, free up storage safely, and keep everyday tools one shortcut away.**

Free and open source. A native Mac app with no account, no ads and no tracking.

### [Download for Mac](https://github.com/heron15/MacCare/releases/latest/download/MacCare.dmg)

macOS 15 or later · Apple silicon (M1 or newer) · [All versions](https://github.com/heron15/MacCare/releases) · [What's new](CHANGELOG.md)

<img src="docs/images/overview.png" width="820" alt="Overview with CPU, memory, storage, heat and battery">

</div>

## Look after your Mac

- **Overview**: CPU, memory, storage, heat and battery at a glance, with one plain sentence on how your Mac is doing.
- **Processes**: apps, developer servers, background programs and macOS services, each with a plain explanation. Developer servers show their project and port. It lists what you can quit, in an order that stays still while the numbers change; locked macOS processes are one filter away.
- **Storage**: finds caches, build output, `node_modules`, logs and Trash, and says what is safe to remove. Nothing is deleted without your confirmation.
- **Docker**: shows what Docker stores and cleans build cache and unused images.
- **Menu bar**: live CPU, memory, storage and heat, and an alert when something keeps the CPU busy. MacCare stays here after ⌘Q, so your tools and shortcuts keep working. Choose **Quit** in the menu bar window to stop it, or change this in Settings.

## Everyday tools

Turn each tool on or off, and change its shortcut, inside the app.

| Tool | Default shortcut | What it does |
|---|---|---|
| Clipboard | ⌃⌥V | History of copied text, images and files, with search and pinning. Off until you turn it on |
| Screenshot | ⌃⌥S area, ⌃⌥F screen | Select, draw, hide details, then copy or save |
| Copy Text | ⌃⌥T | Select any area to copy the text in it, also from pictures and videos. Reads English and Bangla |
| Screen Recorder | ⌃⌥R | Record a screen or an area with microphone, noise reduction, computer sound and camera |
| Color Picker | ⌃⌥C | Pick any color and copy it as HEX, RGB, HSL, HSB, Flutter or SwiftUI code |
| File Shelf | ⌃⌥D | Park files, then drag them out to move or copy |
| Network Speed | – | Download and upload speed in the menu bar, today's total and the busiest apps. Off until you turn it on |

### Copy Text

Press ⌃⌥T and drag over the text. It is on your clipboard when you let go, and you can correct it before pasting.

<img src="docs/images/copy-text.png" width="600" alt="Selecting three lines of Bangla text on the screen">

Small text, handwriting and decorative fonts are less reliable, so check names and numbers.

## Install

1. [Download MacCare.dmg](https://github.com/heron15/MacCare/releases/latest/download/MacCare.dmg), open it and drag MacCare to Applications.
2. Open MacCare. macOS blocks it the first time, because the app is not notarized by Apple.
3. Go to **System Settings → Privacy & Security**, scroll down and choose **Open Anyway** next to MacCare.

**Update:** MacCare does not update itself. Download the new version and replace the old one in Applications. macOS may then ask for permissions such as Screen Recording again. If one is on but does not work, remove MacCare from that list and add it again.

**Remove:** choose **Quit** in the MacCare menu bar window, then move MacCare to the Trash. The clipboard history is in `~/Library/Application Support/MacCare`; delete that folder too if you do not want to keep it.

## Privacy

- Everything happens on your Mac. MacCare has no server, no account and no analytics.
- Clipboard history is off until you turn it on. What password managers mark as secret is never read.
- Copy Text reads the picture in memory. It is never saved or sent.

## Permissions

macOS asks for each one the first time it is needed:

| Permission | Used for |
|---|---|
| Screen Recording | Screenshots, screen recording and Copy Text |
| Accessibility | Pasting directly from the clipboard history. Without it, the item is only copied |
| Microphone, Camera | Voice and camera in recordings |

## Safety rules

**Stopping processes**
- macOS processes, processes of other users and MacCare itself are protected.
- PID and start time are checked right before each signal, so a reused PID is never hit.
- Databases can only be stopped cleanly, never forced.

**Deleting files**
- Only locations listed in `CleanupCatalog` can be removed. `DeletionGuard` checks this again for every item, just before removal.
- Paths that lead through symbolic links are refused.
- Docker is cleaned through its own command line tool, only on this Mac. Containers and volumes are never touched.
- Data in use is skipped, such as the cache of an open app or a project whose server is running.
- Tool caches are deleted directly. Most items marked “Check first” go to the Trash. Go modules and the Trash itself are deleted permanently.

**Clipboard**
- Stored in `~/Library/Application Support/MacCare/clipboard.sqlite`, readable only by you. It is not encrypted by the app; FileVault protects it.
- Copies that a password manager marks as secret are never read. Deleted entries are overwritten in the file.

## Build it yourself

Needs Xcode 16 or later. The Swift code has no third-party dependencies.

Building the app also needs `cmake` (`brew install cmake`, or the one from the Android SDK). `scripts/build-ocr.sh` uses it once to build the Bangla text reader from [Tesseract](https://github.com/tesseract-ocr/tesseract) and [Leptonica](https://github.com/DanBloomberg/leptonica), downloaded at fixed versions and checked. With `swift run`, Copy Text reads English only.

```bash
open Package.swift      # open in Xcode
swift test              # run the tests
scripts/build-app.sh    # create dist/MacCare.app
scripts/make-dmg.sh     # create the installer, dist/MacCare-<version>.dmg
scripts/release.sh      # publish the current version on GitHub
scripts/make-icon.sh    # redraw the app icon after changing LogoMark.swift
```

The tests for Bangla text run once `scripts/build-ocr.sh` has been used.

Notifications and “Open at login” only work in the built app, not with `swift run`.

`scripts/build-app.sh` signs with your Apple Development certificate when there is one, so macOS keeps these permissions after a rebuild.

## Structure

```
Sources/
  MacCareCore/        Logic without UI
    System/           CPU, memory, disk, battery and heat readings
    Processes/        Listing, grouping, protection and stopping
    Cleanup/          Rules, scanning, deletion checks and removal
    Docker/           Docker usage and cleanup, through its command line tool
    Clipboard/        History database (SQLite)
    Capture/          Screenshots, selection and drawing
    Text/             Reading text: macOS finds lines and reads English, BanglaReader reads Bangla
    Recording/        Screen recording, sound mixing and noise reduction
    Network/          Speed from the kernel's byte counters, and use per app
    Color/, Files/, Shortcuts/
    Support/          Small shared helpers
  MacCare/            SwiftUI app
    App/              Entry point, dependency setup, navigation
    Stores/           Observable state, one store per concern
    Services/         Notifications and System Settings links
    DesignSystem/     Shared components, formatting, wording
    Features/         One folder per screen
    Tools/            One folder per tool, plus shared panels, shortcuts and permissions
Helpers/BanglaReader/ Small program that reads Bangla, run by the app only while it is needed
Tests/MacCareCoreTests/
```

Data flows one way: core services → stores → views. Views call store methods and never touch the system directly.
`AppEnvironment` creates all stores and is the only place that connects them.

## Add a tool

1. Add it to `ToolID` and its actions to `ToolAction` in `ToolCatalog.swift`.
2. Put its logic in `MacCareCore`, its state in a store and its windows in `Tools/`.
3. Connect it in `ToolCoordinator` and give it a section in `ToolPage`.

## Add a cleanup location

Add a `CleanupRule` to `CleanupCatalog.swift`. Its `guide` is shown behind the info button and must say what happens, what to reinstall and the risk. Use `.safe` only for data that is recreated automatically.

## Contributing

Bug reports, ideas and pull requests are welcome. Please [open an issue](https://github.com/heron15/MacCare/issues) first for larger changes, and run `swift test` before sending a pull request. For a bug, add your macOS version, your Mac model and the steps that lead to it. Contributions are published under the license below.

## Developer

MacCare is made by **Heronmoy Biswas**, software engineer and Flutter app developer.

[GitHub](https://github.com/heron15) · [LinkedIn](https://www.linkedin.com/in/heronmoy15/)

## License

Copyright © 2026 Heronmoy Biswas. MacCare is free software under the [GNU General Public License v3](LICENSE), with [additional terms](NOTICE.md).

You may use, study, change and share it. If you share a changed version, you must:

- publish its source code under the same license,
- keep the author's credit in the app and in the source code,
- mark it as changed, and give it its own name and logo.

Versions up to 1.0.6 were released under the MIT License.

The app includes Tesseract and its Bangla model (Apache 2.0) and Leptonica (BSD 2-Clause). Their licenses are in the app, in `Contents/Resources/BanglaReader`.
