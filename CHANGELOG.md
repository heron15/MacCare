# Changelog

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
