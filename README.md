# MacCare

A native macOS app that shows what your Mac is doing, frees storage safely, and brings everyday tools together in the menu bar.

- **Overview**: CPU, memory, storage, heat and battery, plus what uses the most CPU.
- **Processes**: apps, developer servers, background programs and macOS services, with a plain explanation of each. Dev servers show their project and port.
- **Storage**: caches, build output, `node_modules`, logs and Trash. Nothing is deleted without your confirmation.
- **Docker**: opens Docker if needed, shows what it stores, and cleans build cache and unused images.
- **Menu bar**: live CPU, memory, storage and heat, and an alert when something keeps the CPU busy.

**Tools** can be turned on and off one by one, and each has its own shortcut:

| Tool | Default shortcut | What it does |
|---|---|---|
| Clipboard (off until you turn it on) | ⌃⌥V | History of text, images and files, with search and pinning |
| Screenshot | ⌃⌥S area, ⌃⌥F screen | Select, draw, hide details, copy or save |
| Screen Recorder | ⌃⌥R | Screen or area, microphone with noise reduction, computer sound, camera |
| Color Picker | ⌃⌥C | HEX, RGB, HSL, HSB, Flutter and SwiftUI codes |
| File Shelf | ⌃⌥D | Park files, then drag them out to move or copy |

## Install

**[Download the latest MacCare.dmg](https://github.com/heron15/MacCare/releases/latest/download/MacCare.dmg)**

Needs macOS 15 or later on a Mac with Apple silicon (M1 or newer).

1. Open the DMG and drag MacCare to Applications.
2. Open MacCare. macOS blocks it the first time, because the app is not notarized by Apple.
3. Go to **System Settings → Privacy & Security**, scroll down and choose **Open Anyway** next to MacCare.

After an update, macOS may ask for permissions such as Screen Recording again. If one is on but does not work, remove MacCare from that list and add it again.

## Develop

Needs Xcode 16 or later. There are no third-party dependencies.

```bash
open Package.swift      # open in Xcode
swift test              # run the tests
scripts/build-app.sh    # create dist/MacCare.app
scripts/make-dmg.sh     # create the installer, dist/MacCare-<version>.dmg
scripts/release.sh      # publish the current version on GitHub
scripts/make-icon.sh    # redraw the app icon after changing LogoMark.swift
```

Notifications and “Open at login” only work in the built app, not with `swift run`.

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
    Recording/        Screen recording, sound mixing and noise reduction
    Color/, Files/, Shortcuts/
    Support/          Small shared helpers
  MacCare/            SwiftUI app
    App/              Entry point, dependency setup, navigation
    Stores/           Observable state, one store per concern
    Services/         Notifications and System Settings links
    DesignSystem/     Shared components, formatting, wording
    Features/         One folder per screen
    Tools/            One folder per tool, plus shared panels, shortcuts and permissions
Tests/MacCareCoreTests/
```

Data flows one way: core services → stores → views. Views call store methods and never touch the system directly.
`AppEnvironment` creates all stores and is the only place that connects them.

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

## Permissions

macOS asks for each one the first time it is needed:

| Permission | Used for |
|---|---|
| Screen Recording | Screenshots and screen recording |
| Accessibility | Pasting directly from the clipboard history. Without it, the item is only copied |
| Microphone, Camera | Voice and camera in recordings |

`scripts/build-app.sh` signs with your Apple Development certificate when there is one, so macOS keeps these permissions after a rebuild.

## Add a tool

1. Add it to `ToolID` and its actions to `ToolAction` in `ToolCatalog.swift`.
2. Put its logic in `MacCareCore`, its state in a store and its windows in `Tools/`.
3. Connect it in `ToolCoordinator` and give it a section in `ToolPage`.

## Add a cleanup location

Add a `CleanupRule` to `CleanupCatalog.swift`. Its `guide` is shown behind the info button and must say what happens, what to reinstall and the risk. Use `.safe` only for data that is recreated automatically.

## License

[MIT](LICENSE)
