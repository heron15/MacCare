// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

/// Plain-language descriptions of common macOS processes.
enum SystemProcessCatalog {
    static func explanation(for name: String) -> String {
        descriptions[name] ?? "Part of macOS."
    }

    private static let descriptions: [String: String] = [
        "kernel_task": "The macOS kernel. High CPU here is often macOS slowing other work down to cool the Mac.",
        "launchd": "Starts and supervises every other process.",
        "WindowServer": "Draws everything on screen. Many windows, displays or animations raise its CPU use.",
        "mds": "Spotlight indexing. Busy after large file changes, then settles.",
        "mds_stores": "Spotlight indexing. Busy after large file changes, then settles.",
        "mdworker_shared": "Spotlight indexing. Busy after large file changes, then settles.",
        "backupd": "Time Machine is backing up.",
        "photoanalysisd": "Photos is analysing your library, usually while the Mac is idle.",
        "photolibraryd": "Manages your Photos library.",
        "mediaanalysisd": "Analyses photos and videos, usually while the Mac is idle.",
        "bird": "Syncs iCloud Drive.",
        "cloudd": "Syncs iCloud data.",
        "fileproviderd": "Syncs cloud folders in Finder.",
        "XprotectService": "Apple's built-in malware scanner.",
        "syspolicyd": "Checks apps for security before they open.",
        "trustd": "Checks security certificates.",
        "coreaudiod": "Handles all sound.",
        "bluetoothd": "Handles Bluetooth devices.",
        "mDNSResponder": "Finds websites and devices on your network.",
        "softwareupdated": "Checks for and downloads macOS updates.",
        "Finder": "Shows your files and desktop.",
        "Dock": "Shows the Dock, Mission Control and wallpaper.",
        "corespotlightd": "Keeps Spotlight search results up to date.",
        "fseventsd": "Records file changes for other apps.",
    ]
}
