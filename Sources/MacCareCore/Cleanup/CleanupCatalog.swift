// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

/// Every location the app may clean. To support a new tool, add a rule here.
public enum CleanupCatalog {
    public static let rules: [CleanupRule] = developer + projects + applications + system

    public static func rule(_ id: CleanupRule.ID) -> CleanupRule? {
        rules.first { $0.id == id }
    }

    private static let developer: [CleanupRule] = [
        CleanupRule(
            id: "xcode-derived-data", name: "Xcode build data",
            detail: "Rebuilt on the next build, which will be slower once.",
            guide: CleanupGuide(
                effect: "The next build of each Xcode project starts from zero and takes longer.",
                restore: "No. Xcode recreates it by itself.",
                risk: .low, riskNote: "Your source code is stored elsewhere and is not touched."
            ),
            category: .developer, safety: .safe, removal: .permanent,
            source: .folders(["Library/Developer/Xcode/DerivedData"]),
            blockingApps: ["com.apple.dt.Xcode"]
        ),
        CleanupRule(
            id: "xcode-device-support", name: "iOS device support",
            detail: "Debug files for connected iPhones. Xcode copies them again when you connect a device.",
            guide: CleanupGuide(
                effect: "Xcode prepares your iPhone again the next time you connect it, which can take several minutes.",
                restore: "No. Xcode copies the files from the iPhone by itself.",
                risk: .low, riskNote: "You cannot read crash logs from an old iOS version until a device with that version is connected again."
            ),
            category: .developer, safety: .review, removal: .trash,
            source: .contents(of: "Library/Developer/Xcode/iOS DeviceSupport"),
            blockingApps: ["com.apple.dt.Xcode"]
        ),
        CleanupRule(
            id: "simulator-caches", name: "Simulator caches",
            detail: "Recreated when a simulator starts. Your simulators stay.",
            guide: CleanupGuide(
                effect: "The next simulator start is slower.",
                restore: "No. It is recreated automatically.",
                risk: .low, riskNote: "Simulators and the apps on them stay."
            ),
            category: .developer, safety: .safe, removal: .permanent,
            source: .folders(["Library/Developer/CoreSimulator/Caches"]),
            blockingApps: ["com.apple.iphonesimulator"]
        ),
        CleanupRule(
            id: "gradle-caches", name: "Gradle caches and logs",
            detail: "Android dependencies. Downloaded again on the next build.",
            guide: CleanupGuide(
                effect: "The next Android or Flutter Android build downloads its dependencies again and is much slower once.",
                restore: "No manual install. Gradle downloads everything during the build, so you need internet.",
                risk: .low, riskNote: "Your projects are not touched. An offline build fails until the download is done."
            ),
            category: .developer, safety: .safe, removal: .permanent,
            source: .folders([".gradle/caches", ".gradle/daemon"]),
            blockingApps: ["com.google.android.studio"], blockingTools: [.gradle]
        ),
        CleanupRule(
            id: "gradle-distributions", name: "Gradle versions",
            detail: "Downloaded again when a project needs that version.",
            guide: CleanupGuide(
                effect: "A project that needs a deleted version downloads it on the next build.",
                restore: "No manual install. The project's Gradle wrapper downloads it, so you need internet.",
                risk: .low, riskNote: "Your projects are not touched."
            ),
            category: .developer, safety: .review, removal: .trash,
            source: .contents(of: ".gradle/wrapper/dists"),
            blockingApps: ["com.google.android.studio"], blockingTools: [.gradle]
        ),
        CleanupRule(
            id: "swift-caches", name: "Swift and CocoaPods caches",
            detail: "Downloaded packages. Fetched again when needed.",
            guide: CleanupGuide(
                effect: "The next package resolve or “pod install” downloads packages again.",
                restore: "No manual install. It happens during the next build or “pod install”.",
                risk: .low, riskNote: "Packages already installed in your projects stay."
            ),
            category: .developer, safety: .safe, removal: .permanent,
            source: .folders(["Library/Caches/org.swift.swiftpm", "Library/Caches/CocoaPods"]),
            blockingApps: ["com.apple.dt.Xcode"]
        ),
        CleanupRule(
            id: "javascript-caches", name: "npm, pnpm, Yarn and Bun caches",
            detail: "Downloaded packages. Fetched again on the next install.",
            guide: CleanupGuide(
                effect: "The next npm, pnpm, Yarn or Bun install is slower.",
                restore: "No. Packages are downloaded again when a project needs them.",
                risk: .low, riskNote: "The node_modules folders in your projects keep working."
            ),
            category: .developer, safety: .safe, removal: .permanent,
            source: .folders([
                ".npm/_cacache", "Library/Caches/pnpm", "Library/Caches/Yarn",
                "Library/Caches/node-gyp", "Library/Caches/typescript", ".bun/install/cache",
            ])
        ),
        CleanupRule(
            id: "javascript-stores", name: "npx tools and pnpm store",
            detail: "Fetched again when needed. Close editors and tools started with npx first.",
            guide: CleanupGuide(
                effect: "Tools started with npx, including some editor and AI plugins, are downloaded again on their next start.",
                restore: "No manual install, but you need internet the next time.",
                risk: .medium, riskNote: "A tool that is open right now may stop working until you restart it."
            ),
            category: .developer, safety: .review, removal: .trash,
            source: .folders([".npm/_npx", "Library/pnpm/store"]),
            blockingTools: [.nextJS, .vite, .node]
        ),
        CleanupRule(
            id: "go-build-cache", name: "Go build cache",
            detail: "Rebuilt on the next build, which will be slower once.",
            guide: CleanupGuide(
                effect: "The next build of each Go project is slower.",
                restore: "No. Go recreates it by itself.",
                risk: .low, riskNote: "Source code and installed Go tools stay."
            ),
            category: .developer, safety: .safe, removal: .permanent,
            source: .folders(["Library/Caches/go-build", "Library/Caches/golangci-lint"]),
            blockingTools: [.go]
        ),
        CleanupRule(
            id: "go-modules", name: "Go modules",
            detail: "Dependencies of all Go projects. Downloaded again on the next build, so you need internet.",
            guide: CleanupGuide(
                effect: "Every Go project downloads its dependencies again on the next build.",
                restore: "No manual install. Run “go mod download” or just build, with internet.",
                risk: .medium, riskNote: "This is permanent. Private or removed modules can only be downloaded if you still have access to them."
            ),
            category: .developer, safety: .review, removal: .permanent,
            source: .folders(["go/pkg/mod"]),
            blockingTools: [.go], hasReadOnlyFolders: true
        ),
        CleanupRule(
            id: "dart-packages", name: "Flutter and Dart packages",
            detail: "Run “flutter pub get” in each project afterwards.",
            guide: CleanupGuide(
                effect: "Flutter and Dart projects show errors until their packages are downloaded again.",
                restore: "Yes, one command: run “flutter pub get” in each project.",
                risk: .medium, riskNote: "Your code is not touched. Changes you made inside a downloaded package are lost."
            ),
            category: .developer, safety: .review, removal: .trash,
            source: .folders([".pub-cache/hosted"]),
            blockingTools: [.flutter]
        ),
        CleanupRule(
            id: "python-caches", name: "Python package cache",
            detail: "pip downloads packages again when needed.",
            guide: CleanupGuide(
                effect: "The next “pip install” downloads packages again.",
                restore: "No. Installed Python packages keep working.",
                risk: .low, riskNote: "Your environments are not touched."
            ),
            category: .developer, safety: .safe, removal: .permanent,
            source: .folders(["Library/Caches/pip"])
        ),
        CleanupRule(
            id: "homebrew-cache", name: "Homebrew downloads",
            detail: "Installers of tools you already have.",
            guide: CleanupGuide(
                effect: "Nothing changes. These are installers that were already used.",
                restore: "No. Installed Homebrew tools keep working.",
                risk: .low, riskNote: "Nothing depends on these files."
            ),
            category: .developer, safety: .safe, removal: .permanent,
            source: .folders(["Library/Caches/Homebrew"])
        ),
        CleanupRule(
            id: "tool-caches", name: "Browser test and AI model downloads",
            detail: "Playwright browsers and PyTorch, Hugging Face and Firebase downloads. Large to fetch again.",
            guide: CleanupGuide(
                effect: "Browser tests and AI models do not run until their files are downloaded again.",
                restore: "Yes. For Playwright run “npx playwright install”. Models usually download again on first use.",
                risk: .medium, riskNote: "Models you saved in these folders yourself are not downloaded again. Check before emptying the Trash."
            ),
            category: .developer, safety: .review, removal: .trash,
            source: .folders([
                "Library/Caches/ms-playwright", ".cache/torch", ".cache/huggingface", ".cache/firebase", ".cache/puppeteer",
            ])
        ),
        CleanupRule(
            id: "dart-analysis", name: "Dart analysis cache",
            detail: "Used by the editor for Flutter code hints. Recreated automatically.",
            guide: CleanupGuide(
                effect: "The editor analyses each Flutter project again, so code hints take a moment the first time.",
                restore: "No. It is recreated automatically.",
                risk: .low, riskNote: "Your code and packages are not touched."
            ),
            category: .developer, safety: .safe, removal: .permanent,
            source: .folders([".dartServer/.analysis-driver"]),
            blockingTools: [.flutter]
        ),
        CleanupRule(
            id: "android-ndk", name: "Android NDK versions",
            detail: "Native build tools for Android. Keep the versions your projects use.",
            guide: CleanupGuide(
                effect: "Android projects that use a deleted version download it on the next build.",
                restore: "Sometimes. Gradle usually downloads it by itself. Otherwise install it in Android Studio's SDK Manager.",
                risk: .medium, riskNote: "A project pinned to a deleted version does not build until that version is back. Each one is about 3 GB."
            ),
            category: .developer, safety: .review, removal: .trash,
            source: .contents(of: "Library/Android/sdk/ndk"),
            blockingApps: ["com.google.android.studio"], blockingTools: [.gradle]
        ),
        CleanupRule(
            id: "vscode-caches", name: "VS Code caches",
            detail: "Temporary files and old extension installers. Your settings and extensions stay.",
            guide: CleanupGuide(
                effect: "VS Code may start slower once.",
                restore: "No. VS Code, its extensions and settings stay.",
                risk: .low, riskNote: "Unsaved files, settings and chat history are stored elsewhere and are not touched."
            ),
            category: .developer, safety: .safe, removal: .permanent,
            source: .folders([
                "Library/Application Support/Code/CachedExtensionVSIXs", "Library/Application Support/Code/Cache",
                "Library/Application Support/Code/CachedData", "Library/Application Support/Code/Code Cache",
                "Library/Application Support/Code/GPUCache", "Library/Application Support/Code/logs",
            ]),
            blockingApps: ["com.microsoft.VSCode"]
        ),
    ]

    private static let projects: [CleanupRule] = [
        CleanupRule(
            id: "project-builds", name: "Project build output",
            detail: "Flutter “build” and Next.js “.next” folders. Recreated by the next build.",
            guide: CleanupGuide(
                effect: "The app must be built again before you can run or release it.",
                restore: "No. The next “flutter run”, “flutter build” or “next build” recreates it.",
                risk: .medium, riskNote: "Finished APK, AAB or IPA files inside “build” are removed too. Copy any release you want to keep first."
            ),
            category: .projects, safety: .review, removal: .trash,
            source: .projectArtifacts([
                ProjectArtifact(folderName: "build", markerFile: "pubspec.yaml"),
                ProjectArtifact(folderName: ".dart_tool", markerFile: "pubspec.yaml"),
                ProjectArtifact(folderName: ".next", markerFile: "package.json"),
            ])
        ),
        CleanupRule(
            id: "project-dependencies", name: "Project dependencies",
            detail: "Best for projects you no longer work on. Reinstall with npm install or pod install.",
            guide: CleanupGuide(
                effect: "The project does not run until its dependencies are installed again.",
                restore: "Yes. Run “npm install” (or pnpm, yarn) or “pod install” in the project.",
                risk: .medium, riskNote: "Without a lock file you may get newer package versions. Manual changes inside node_modules are lost."
            ),
            category: .projects, safety: .review, removal: .trash,
            source: .projectArtifacts([
                ProjectArtifact(folderName: "node_modules", markerFile: "package.json"),
                ProjectArtifact(folderName: "Pods", markerFile: "Podfile"),
            ])
        ),
    ]

    private static let applications: [CleanupRule] = [
        CleanupRule(
            id: "app-caches", name: "App caches",
            detail: "Temporary files of your apps. An app may load slower the first time.",
            guide: CleanupGuide(
                effect: "Each app recreates its cache and may open slower the first time.",
                restore: "No. The apps stay installed.",
                risk: .low, riskNote: "Rarely, an app keeps offline downloads here. Items go to the Trash, so you can put them back."
            ),
            category: .applications, safety: .review, removal: .trash,
            source: .contents(of: "Library/Caches", excluding: appCacheExclusions)
        ),
    ]

    private static let system: [CleanupRule] = [
        CleanupRule(
            id: "logs", name: "Log files",
            detail: "Only useful for investigating problems.",
            guide: CleanupGuide(
                effect: "Old log and crash files are gone.",
                restore: "No.",
                risk: .low, riskNote: "You only miss them if you are investigating a past problem."
            ),
            category: .system, safety: .review, removal: .trash,
            source: .contents(of: "Library/Logs")
        ),
        CleanupRule(
            id: "trash", name: "Trash",
            detail: "Deleted for good. Check that you do not need anything in it.",
            guide: CleanupGuide(
                effect: "Everything in the Trash is deleted.",
                restore: "Nothing can be restored afterwards.",
                risk: .high, riskNote: "This is permanent. Open the Trash and check it first."
            ),
            category: .system, safety: .review, removal: .permanent,
            source: .contents(of: ".Trash")
        ),
    ]

    /// Apple's own caches are managed by macOS. Folders with a dedicated rule are left to that rule.
    private static let appCacheExclusions: CleanupRule.Exclusions = {
        let prefix = "Library/Caches/"
        let claimed = developer.flatMap { rule -> [String] in
            guard case let .folders(paths) = rule.source else { return [] }
            return paths.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
        }
        return CleanupRule.Exclusions(
            names: Set(claimed).union(["GeoServices", "CloudKit", "FamilyCircle", "PassKit", "Metadata"]),
            prefixes: ["com.apple.", "."]
        )
    }()
}
