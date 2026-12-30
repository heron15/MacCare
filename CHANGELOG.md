# Changelog

## 1.7.0

- **Run Flutter apps inside MacCare.** **Run** in Projects no longer needs Terminal: see the log, use **Hot Reload** (⌘R) and **Restart** (⇧⌘R), and stop the app from the same place. On an Android phone, its screen opens in a window too. Running in Terminal is still there, in the menu next to Run.
- **Android phones connect by themselves.** Scan a QR code once under Wireless debugging. From then on the phone connects whenever it is in the same Wi-Fi with Wireless debugging on.
- **Install by QR code**, also in Projects: MacCare builds the APK and shows a code. Any Android phone that scans it downloads and installs the app, without Developer options. Choose **Same Wi-Fi**, or **Anywhere** for phones on mobile data. Anywhere uses Cloudflare's free links, which do not work at all times. MacCare tells you when they do not. A new build keeps the same code, and sharing ends by itself after two hours.
- Fixed: a public link could be shown before it worked. MacCare now waits until Cloudflare has really set it up, and says so when it does not.

## 1.6.0

- **Rename Files.** Choose a folder and clean up the names in it: cut text such as `1080p` or a website name out of every name, or replace dots with spaces. Set as many rules as you like, pick all files or only some, and see each new name before anything changes. The file type, such as `.mp4`, always stays, no file is ever replaced, and **Undo** brings the old names back.
- **Same name with numbers**, also in Rename Files: give photos, videos or any other files one name, such as `Book 1`, `Book 2` and `Book 3`. Choose how the number looks, where it starts, and the order: by name, by date or by dragging.

## 1.5.0

- **Ports in the menu bar.** See the local servers of your projects, open one in the browser or stop it, without opening the main window.
- **Simulators in the menu bar.** Start and stop iOS simulators and Android emulators from the same place. Both lists are only read while the menu bar window is open.
- **Permissions from an old version no longer get in the way.** After updating from 1.4.1 or older, Screen Recording and Accessibility could look turned on but not work. **Allow…** now removes the old entry and asks again, so you no longer have to remove MacCare from the list yourself.

If you update from 1.4.2, your permissions stay as they are.

## 1.4.2

- **Permissions stay after an update.** macOS did not recognize MacCare after each update, so Screen Recording, Accessibility and the others looked turned on but did not work. Every version is now signed with the same certificate.

**Once, after this update:** give the permissions again. In System Settings → Privacy & Security, remove MacCare from each list it is in, then turn it on again and reopen MacCare. Later updates keep them.

## 1.4.1

- **Uninstall Apps** finds more of what an app leaves behind: containers it shares with its widgets, services and settings installed for all users, folders below the one of its maker such as `Google/Chrome`, and hidden folders such as `~/.vscode`. Files that only look like they belong to the app are listed but not selected, so you decide.

## 1.4.0

**Projects** now looks after the inside of a Flutter app too. Choose one and use the new pages next to **Run**:
- **Assets**: every picture, icon, animation, sound and font with its size, and which ones no code uses. Drop files in, and they get a clean name, a line in `pubspec.yaml` and a constant such as `AssetsPath.home`. Removing an asset moves it to the Trash and takes its constant out of the code. Also renames files together with the code that uses them, converts pictures to WebP, and cleans up paths whose file is gone.
- **Online**: search free icons (in your own color), pictures and Lottie animations, or paste a link, and add them straight to the project.
- **Colors**: the colors of `AppColors` and similar classes, unused ones included.
- **Packages**: what the app uses, what no code imports, newer versions, and search on pub.dev.
- **Permissions**: turn Android permissions on and off with a switch.

Fixed: after switching between two projects quickly, the page could show the version and builds of the other one.

## 1.3.0

- **Projects** and **Flutter Release** are now one page. Choose a project to run it, build it, raise its version or copy its signing keys. Filters at the top show only the kinds of projects you have, such as Flutter or Node.js.
- **File Shelf** opens when you shake a file while you drag it, and closes again if you drop the file somewhere else. Finished Flutter builds can be dragged straight from their project, also to the shelf.
- A new look for the sidebar. A click on the section that is already open goes back to its first page.

## 1.2.1

- The page of a tool now shows the **Allow…** button whenever a permission is missing. Before, the button could stay hidden, so Snippets waited for the Accessibility permission without saying how to give it.

## 1.2.0

**MacCare updates itself**
- It looks for a new version once a day and shows it on the About page. One click downloads it, checks that it comes from the developer, and replaces the app. Turn the daily check off in Settings.

**Quick Search** (⌃⌥K) finds much more:
- Apps, files and folders, your saved copies and your snippets.
- Sums: type `1,200 * 15%` and press Return to copy the result.
- Actions: stop a port, share it, start or stop a service, turn the display off, show hidden files in Finder, restart Finder or the Dock.

**Snippets**, a new tool
- Type a short word such as `;mail` in any app and it becomes the text you saved for it. A snippet can include today's date, the time and the clipboard. Off until you turn it on.

**Dev Tools**
- **Share a port**: a public `https` link for a local server or the Webhook Catcher, to show a client or to receive real webhooks. Uses `cloudflared`, and ends when you stop it or quit MacCare.
- **Services**: start, stop and restart Homebrew services such as PostgreSQL and Redis, and Docker containers.
- **Identity Guard**: which Git name and email each project uses, next to your GitHub, Firebase and Google Cloud accounts. Set the email a folder of projects should use, and fix a wrong one with a click.
- **Flutter Release**: raise the version in `pubspec.yaml`, see the app IDs, find the APK, AAB and IPA you built, and copy the SHA-1 and SHA-256 of your signing keys.
- **Devices**: a live log with search and levels, the files of an Android phone, Android over Wi-Fi, the phone's screen on your Mac (with `scrcpy`), and the data folder of a simulator app.

**Cleaner**
- **Large Files**: the files that take the most space in your home folder, by size and age. Move the ones you choose to the Trash.
- **Uninstall Apps**: remove an app together with the settings and caches it leaves behind. Everything goes to the Trash.

**Converter**
- **Video**: make a video smaller, cut a part out without losing quality, turn a part into a GIF, or save the sound.

## 1.1.0

**Dev Tools**, a new page with ten helpers for developers:
- **Ports**: see which server uses a port, stop it, or open it on your phone with a QR code.
- **Text Toolbox**: format JSON, create Dart and TypeScript models, read JWTs, and convert Base64, URLs, time, hashes and UUIDs. Includes a regex tester.
- **Devices**: start iOS simulators and Android emulators, install apps, open deep links, take screenshots, switch dark mode and clear app data. Also works with Android phones.
- **Projects**: all your projects with their Git state. Open one in your editor or run its commands in Terminal.
- **Image Tools**: make pictures smaller, convert them to WebP, JPEG, PNG, HEIC or AVIF, and create all icon sizes for Flutter and Next.js.
- **Env Compare**: find variables that are missing in an `.env` file. Values are never shown.
- **Webhook Catcher**: receive requests on this Mac and look at their headers and body.
- **Site Monitor**: a message when a site is down or its certificate ends soon. Off until you add a site.
- **Keep Awake**: stop your Mac from sleeping for a while.
- **Quick Search** (⌃⌥K): open any tool, project or port.

**Converter**, a new page for documents. Everything happens on your Mac, and the originals stay as they are:
- **PDF to Image**: save all or some pages as PNG, JPEG, WebP, HEIC or AVIF.
- **Image to PDF** and **Merge PDF**: put pictures and PDFs into one PDF, in the order you choose.
- **Split PDF**: save each page, chosen pages or page ranges as new PDFs.
- **Excel to PDF**: save `.xlsx`, `.xlsm` and CSV tables as a PDF or as pictures.

**Cleaner**, a new page that brings Storage and Docker together and adds:
- **WhatsApp**: see what photos, videos, voice messages and documents take up, and move old ones to the Trash. Messages are never touched.
- **Project builds**: a page each for Flutter, Next.js, React, Node.js, Python, Java / Kotlin, PHP, Rust and Swift. It lists your projects with the size of their build folders and packages, and moves the ones you choose to the Trash.
- Storage also finds the build folders of Gradle, OpenNext, Rust and other tools, and Python and PHP packages.

**Processes**
- A Python server that runs on Xcode's Python has its own row now. Before, it was counted as part of Xcode.

## 1.0.8

- ⌘Q now closes the window and keeps the menu bar and tools running. Choose **Quit** in the menu bar window to stop MacCare, or change this in Settings.

## 1.0.7

- New **About** page with the version, project links and the developer.
- MacCare is now licensed under the GNU GPL v3 with additional terms that keep the author's credit. Earlier versions stay under the MIT License.

## 1.0.6

- Processes shows only what you can quit. Choose **Locked** or **Everything** in the filter to see the rest.
- Rows in Processes stay in place while the numbers change. **Sort Again** puts them in the current order.
- The menu bar window no longer lists the busiest processes. They are in Processes.

## 1.0.5

**New tools**
- **Copy Text** (⌃⌥T): select any area of the screen to copy the text in it, in English and Bangla. Works without internet.
- **Network Speed**: download and upload speed in the menu bar, with today's total and the apps that use the network. Turn it on in the app.

**Better**
- New Overview with a plain summary, larger charts, and a layout that adapts to the window.
- The clipboard and file shelf can be moved, closed with a button, and remember their place. The clipboard can also be resized.
- Choosing an area to record now has clear buttons to use the area, record right away, pick the full screen or cancel.

## 1.0.1

First public version: system monitor, processes, storage cleanup, Docker, clipboard history, screenshots, screen recorder, color picker and file shelf.
