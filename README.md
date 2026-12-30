<div align="center">

<img src="docs/images/icon.png" width="112" alt="MacCare icon">

# MacCare

**One free app that looks after your Mac and keeps the small tools you reach for every day one shortcut away.**

Clean up storage safely, see what is running, and stop installing a separate app for the clipboard, screenshots, text from the screen, snippets, video and PDF conversion, and your developer chores.

Free and open source · No account, no ads, no tracking · Native, small and quiet

### [Download for Mac](https://github.com/heron15/MacCare/releases/latest/download/MacCare.dmg)

macOS 15 or later · Apple silicon (M1 or newer) · [All versions](https://github.com/heron15/MacCare/releases) · [What's new](CHANGELOG.md)

<img src="docs/images/overview.png" width="820" alt="Overview with CPU, memory, storage, heat and battery">

</div>

Or install it with [Homebrew](https://brew.sh):

```bash
brew tap heron15/maccare https://github.com/heron15/MacCare
brew trust heron15/maccare     # newer versions of Homebrew ask for this once
brew install --cask maccare
```

## What is inside

| You want to | MacCare has |
|---|---|
| Get space back | **Cleaner**: caches, build folders of your projects, large files, apps with everything they leave behind, Docker and WhatsApp media. Nothing is removed without your confirmation |
| Know why your Mac is slow or hot | **Overview** and **Processes**, with a plain sentence for everything that runs |
| Find or start anything | **Quick Search** (⌃⌥K): apps, files, projects, ports, saved copies and snippets. It also works out sums |
| Copy, capture and type less | **Clipboard** history, **Screenshot**, **Screen Recorder**, **Copy Text** from the screen in English and Bangla, **Color Picker**, **File Shelf** and **Snippets** |
| Convert a file | **Converter**: PDFs, pictures, Excel tables and videos, without uploading them anywhere |
| Clean up file names | **Rename Files**: cut or replace text in many names at once, such as those of downloaded movies, or number files as `Book 1`, `Book 2` |
| Get developer chores done | **Dev Tools**: ports, devices and their logs, Flutter releases, services, public links, Git identities, JSON and more |

It is one native app of about 30 MB. Tools work only while you use them, and MacCare updates itself when you ask it to.

## Look after your Mac

- **Overview**: CPU, memory, storage, heat and battery at a glance, with one plain sentence on how your Mac is doing.
- **Processes**: apps, developer servers, background programs and macOS services, each with a plain explanation. Developer servers show their project and port. It lists what you can quit, in an order that stays still while the numbers change; locked macOS processes are one filter away.
- **Cleaner → Storage**: finds caches, build output, `node_modules`, logs and Trash, and says what is safe to remove. Nothing is deleted without your confirmation.
- **Cleaner → Docker**: shows what Docker stores and cleans build cache and unused images.
- **Cleaner → Project builds**: a page each for Flutter, Next.js, React, Node.js, Python, Java / Kotlin, PHP, Rust and Swift, with the build folders and packages of every project. Pick projects and move them to the Trash.
- **Cleaner → Large Files**: the largest files in your home folder, by size and age. Move the ones you choose to the Trash.
- **Cleaner → Uninstall Apps**: removes an app together with its settings, caches, shared containers, background services and hidden folders. What only looks like a file of the app is listed without being selected, so you decide. Everything goes to the Trash, so you can put it back.
- **Cleaner → WhatsApp**: shows how much space photos, videos, voice messages and documents take, and moves those older than an age you choose to the Trash.
- **Menu bar**: live CPU, memory, storage and heat, and an alert when something keeps the CPU busy. Stop a local server, or start and stop a simulator or emulator, without opening the main window. MacCare stays here after ⌘Q, so your tools and shortcuts keep working. Choose **Quit** in the menu bar window to stop it, or change this in Settings.

## Everyday tools

Turn each tool on or off, and change its shortcut, inside the app.

| Tool | Default shortcut | What it does |
|---|---|---|
| Clipboard | ⌃⌥V | History of copied text, images and files, with search and pinning. Off until you turn it on |
| Screenshot | ⌃⌥S area, ⌃⌥F screen | Select, draw, hide details, then copy or save |
| Copy Text | ⌃⌥T | Select any area to copy the text in it, also from pictures and videos. Reads English and Bangla |
| Screen Recorder | ⌃⌥R | Record a screen or an area with microphone, noise reduction, computer sound and camera |
| Color Picker | ⌃⌥C | Pick any color and copy it as HEX, RGB, HSL, HSB, Flutter or SwiftUI code |
| File Shelf | ⌃⌥D | Shake a file while you drag it and the shelf opens next to it. Park files there, then drag them out to move or copy |
| Snippets | – | Type a short word such as `;mail` in any app and it becomes the text you saved, with today's date, the time or the clipboard if you like. Off until you turn it on |
| Network Speed | – | Download and upload speed in the menu bar, today's total and the busiest apps. Off until you turn it on |

## Dev Tools

<img src="docs/images/dev-tools.png" width="820" alt="Dev Tools with a card for each tool">

Thirteen helpers on one page. They work only while you use them, except the ones you start yourself: Webhook Catcher, Site Monitor, Keep Awake and public links.

| Tool | What it does |
|---|---|
| Ports | Which server uses a port. Stop it, open it, scan a QR code to open it on your phone, or share it with a public link |
| Text Toolbox | JSON, Dart and TypeScript models, JWT, Base64, URL, time, hashes, UUID and regex. Nothing leaves your Mac |
| Devices | Start simulators and emulators, install apps, open deep links, take screenshots, switch dark mode, clear app data. Read the live log, browse the files of an Android phone, connect it over Wi-Fi with a QR code and show its screen |
| Projects | Your projects with branch, changes and commits to push, filtered by what they are made with. Open one in your editor or run its commands in Terminal. For Flutter apps also: run on a device with hot reload and the log, let an Android phone install the app by scanning a QR code, build the APK, AAB or IPA and find the finished files, raise the version in `pubspec.yaml`, copy the app IDs and the SHA-1 and SHA-256 of your signing keys, add, find unused and remove assets and colors together with their code, find icons, pictures and animations online, and manage packages and Android permissions |
| Services | Start, stop and restart Homebrew services such as PostgreSQL and Redis, and Docker containers |
| Identity Guard | The Git name and email of every project, next to your GitHub, Firebase and Google Cloud accounts. Warns when a project uses another email than its folder should |
| Image Tools | Smaller pictures, conversion to WebP, JPEG, PNG, HEIC and AVIF, and app icons for Flutter and Next.js |
| Env Compare | Variables missing in an `.env` file. Shows names, never values |
| Webhook Catcher | Receives requests on this Mac and shows headers and body. A public link lets services such as Stripe reach it |
| Site Monitor | A message when a site is down or its certificate ends soon |
| Keep Awake | No sleep during a long build or download |
| Quick Search (⌃⌥K) | Opens apps, files, projects, ports and every tool. Finds saved copies and snippets, works out sums, and runs small actions such as stopping a port or a service |

Devices needs Xcode for simulators, and the Android SDK for emulators and phones. It does not list iPhones connected by cable. Showing a phone's screen needs `scrcpy` (`brew install scrcpy`). A phone connects over Wi-Fi from Android 11 on, with Wireless debugging turned on.

Installing by QR code sends the app straight from your Mac to a phone in the same Wi-Fi. For phones elsewhere, choose **Anywhere**, which needs `cloudflared` (`brew install cloudflared`). The address holds a long random word, and anyone who has it can download the app until you stop sharing, two hours pass or MacCare quits.

Public links need `cloudflared` (`brew install cloudflared`). A link is open to anyone who has it, so it only exists while you keep it on: it ends when you stop it or quit MacCare.

## Converter

Works on your Mac only. The originals stay as they are, and no file is replaced without asking.

| Tool | What it does |
|---|---|
| PDF to Image | All or some pages as PNG, JPEG, WebP, HEIC or AVIF |
| Image to PDF | Photos and scans in one PDF, in your order |
| Merge PDF | Several PDFs and pictures in one PDF |
| Split PDF | Each page, chosen pages or ranges as new PDFs |
| Excel to PDF | `.xlsx`, `.xlsm` and CSV tables as a PDF or as pictures |
| Smaller Video | A video small enough to send, as an MP4 that plays everywhere |
| Cut Video | One part of a video, without encoding it again |
| Video to GIF | Up to 30 seconds of a video as a GIF |
| Video to Sound | The sound of a video as an M4A file |

MacCare draws Excel tables itself, so you do not need Excel. Text, colors, borders, merged cells and number formats are kept. Charts, pictures and conditional colors are left out. Old `.xls` files and files with a password must be saved as `.xlsx` without a password first.

### Copy Text

Press ⌃⌥T and drag over the text. It is on your clipboard when you let go, and you can correct it before pasting.

<img src="docs/images/copy-text.png" width="600" alt="Selecting three lines of Bangla text on the screen">

Small text, handwriting and decorative fonts are less reliable, so check names and numbers.

## Rename Files

Choose a folder, then say what to cut out of the names or replace, such as `1080p` or every dot. The rules run from top to bottom, and every new name is shown before anything changes. Rename everything in the folder or only the files you select, with or without its subfolders.

**Same Name with Numbers** gives every file one name and a number instead, such as `Book 1.jpg` and `Book 2.mp4`. Choose how the number looks, where it starts and how many digits it has. The files are numbered by name, by date, or in the order you drag them into.

**Undo** brings the old names back until you rename again, choose another folder or quit.

## Install

1. [Download MacCare.dmg](https://github.com/heron15/MacCare/releases/latest/download/MacCare.dmg), open it and drag MacCare to Applications. Or use the Homebrew lines at the top of this page.
2. Open MacCare. macOS blocks it the first time, because the app is not notarized by Apple.
3. Go to **System Settings → Privacy & Security**, scroll down and choose **Open Anyway** next to MacCare.

**Update:** MacCare looks for a new version once a day and shows it on the About page. **Install and Reopen** downloads it, checks that it is signed by the developer, and replaces the app. You can turn the daily check off in Settings. Permissions such as Screen Recording stay after an update. Only the step from 1.4.1 or older needs them once more: click **Allow…** in MacCare and turn it on again.

**Remove:** choose **Quit** in the MacCare menu bar window, then move MacCare to the Trash. The clipboard history and your snippets are in `~/Library/Application Support/MacCare`; delete that folder too if you do not want to keep them.

## Privacy

- Everything happens on your Mac. MacCare has no server, no account and no analytics.
- Clipboard history is off until you turn it on. What password managers mark as secret is never read.
- Copy Text reads the picture in memory. It is never saved or sent.
- MacCare uses the internet for four things only: Site Monitor contacts the addresses you add there, the update check asks GitHub once a day which version is the newest, a public link runs through Cloudflare for as long as you keep it on, and the Flutter pages of Projects ask Iconify, Openverse, LottieFiles or pub.dev when you search there or check for new versions. They receive only your search words or the names of the packages. Nothing about you or your Mac is sent.
- Snippets remember only the last few characters you typed, in memory, to notice a shortcut. They are never saved or sent, and macOS hides password fields from every app.
- Identity Guard reads the names of your accounts from the settings of `git`, `gh`, `firebase` and `gcloud`. It never reads or shows their tokens.
- What you type into Text Toolbox and what Webhook Catcher receives stays in memory and is gone when MacCare quits.

## Permissions

macOS asks for each one the first time it is needed:

| Permission | Used for |
|---|---|
| Screen Recording | Screenshots, screen recording and Copy Text |
| Accessibility | Pasting directly from the clipboard history, and replacing a snippet's shortcut while you type. Without it, the text is only copied |
| Microphone, Camera | Voice and camera in recordings |
| Full Disk Access | WhatsApp cleaning, and the Trash in Storage. Turn it on in System Settings, then reopen MacCare |

## Safety rules

**Stopping processes**
- macOS processes, processes of other users and MacCare itself are protected.
- PID and start time are checked right before each signal, so a reused PID is never hit.
- Databases can only be stopped cleanly, never forced.

**Deleting files**
- Only locations listed in `CleanupCatalog` can be removed. `DeletionGuard` checks this again for every item, just before removal.
- Paths that lead through symbolic links are refused.
- Docker is cleaned through its own command line tool, only on this Mac. Containers and volumes are never removed. Services can start and stop a container, nothing more.
- Data in use is skipped, such as the cache of an open app or a project whose server is running.
- Tool caches are deleted directly. Most items marked “Check first” go to the Trash. Go modules and the Trash itself are deleted permanently.

- Project folders: a folder is listed only when a file next to it shows which tool made it. Names people also use for their own code, such as `build` and `dist`, must also be ignored by Git with no file of them tracked. This is checked again right before removing.
- Large Files: only plain files inside the folder that was searched go to the Trash. The Library, hidden folders, `node_modules` and the inside of apps and libraries such as Photos are never searched.
- Uninstall Apps: an app that is open is never removed. Files are only selected for you when they carry the app's own ID or exact name. Similar ones are shown but not selected, and files that another installed app shares are not offered. MacCare never asks for your password: what only an administrator can remove is shown in Finder. Everything goes to the Trash.
- WhatsApp: only photos, videos, audio and documents inside its media folder can be moved to the Trash, and only while WhatsApp is closed. Databases are never touched. WhatsApp cannot always download a removed file again.

**Renaming files**
- The file type, such as `.mp4`, is never part of what a rule can change.
- No file is ever replaced. When two files would get the same name, both keep the one they have.
- Only folders inside your home folder, outside the Library, and on other disks can be opened. Hidden files, unfinished downloads and the inside of apps are left out.

**Updates**
- A download is only installed when it carries a signature made with the developer's private key. The app holds the public half and checks it before the download is even unpacked.
- An older version cannot replace a newer one, and the download is removed again whether the update worked or not.

**Clipboard**
- Stored in `~/Library/Application Support/MacCare/clipboard.sqlite`, readable only by you. It is not encrypted by the app; FileVault protects it.
- Copies that a password manager marks as secret are never read. Deleted entries are overwritten in the file.

## Build it yourself

Needs Xcode 16 or later. The Swift code has no third-party dependencies.

Building the app also needs `cmake` (`brew install cmake`, or the one from the Android SDK). `scripts/build-ocr.sh` uses it once to build the Bangla text reader from [Tesseract](https://github.com/tesseract-ocr/tesseract) and [Leptonica](https://github.com/DanBloomberg/leptonica), downloaded at fixed versions and checked. With `swift run`, Copy Text reads English only and Image Tools cannot write WebP. `scripts/build-webp.sh` builds the WebP writer from [libwebp](https://chromium.googlesource.com/webm/libwebp) in the same way, without cmake.

```bash
open Package.swift      # open in Xcode
swift test              # run the tests
scripts/build-app.sh    # create dist/MacCare.app
scripts/make-dmg.sh     # create the installer, dist/MacCare-<version>.dmg
scripts/release.sh      # publish the current version on GitHub, signed for the app's own updates
scripts/make-icon.sh    # redraw the app icon after changing LogoMark.swift
```

`scripts/release.sh` signs the update with the private key in `~/.config/maccare/update-key`. `swift scripts/update-key.swift public` creates that key the first time and prints its public half, which belongs in `AppInfo.updateKey`. Keep a copy of the key somewhere safe and never commit it: without it, installed copies cannot accept your next version. In a fork, also change `AppInfo.repository`.

The app itself is signed with the certificate in `~/.config/maccare/signing.p12`, which `scripts/signing-certificate.sh` creates once. macOS ties permissions to it, so keep a copy of this file too: with another certificate, everyone has to give the permissions again.

The tests for Bangla text and WebP run once `scripts/build-ocr.sh` and `scripts/build-webp.sh` have been used.

Notifications and “Open at login” only work in the built app, not with `swift run`.

`scripts/build-app.sh` signs with the release certificate, or else with your Apple Development certificate, so macOS keeps the permissions after a rebuild.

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
    Documents/        PDF pages to pictures, merging and splitting
    Spreadsheets/     Reads Excel and CSV files and draws them on pages
    Media/            Smaller videos, cuts, GIFs and sound, with what macOS brings along
    Ports/, TextTools/, Devices/, Projects/, Images/, Env/, Webhooks/, Sites/, Power/, Search/,
    Tunnels/, Services/, Flutter/, Snippets/
                      One folder per developer tool
    Updates/          Finds a new version, checks its signature and replaces the app
    Files/            Moving, copying and renaming files
    Color/, Shortcuts/
    Support/          Small shared helpers
  MacCare/            SwiftUI app
    App/              Entry point, dependency setup, navigation
    Stores/           Observable state, one store per concern
    Services/         Notifications and System Settings links
    DesignSystem/     Shared components, formatting, wording
    Features/         One folder per screen
    Tools/            One folder per tool, plus shared panels, shortcuts and permissions
Helpers/              Small programs that read Bangla and write WebP, run by the app only while they are needed
Casks/                The Homebrew cask. `scripts/release.sh` points it at each new version
Tests/MacCareCoreTests/
```

Data flows one way: core services → stores → views. Views call store methods and never touch the system directly.
`AppEnvironment` creates all stores and is the only place that connects them.

## Add a tool

1. Add it to `ToolID` and its actions to `ToolAction` in `ToolCatalog.swift`.
2. Put its logic in `MacCareCore`, its state in a store and its windows in `Tools/`.
3. Connect it in `ToolCoordinator` and give it a section in `ToolPage`.

## Add a developer tool

1. Add it to `DevToolID` in `DevToolsView.swift`. It then appears in the grid and in Quick Search.
2. Put its logic in `MacCareCore`, its state in a store that `DevToolStores` creates, and its page in `Features/DevTools/`.
3. Work only while the page is visible, with `.task`. Anything that goes on longer must be started by the user and shown on its card.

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

The app includes Tesseract and its Bangla model (Apache 2.0), Leptonica (BSD 2-Clause) and libwebp (BSD 3-Clause). Their licenses are in the app, in `Contents/Resources`.
