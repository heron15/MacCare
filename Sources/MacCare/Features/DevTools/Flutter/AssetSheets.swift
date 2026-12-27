// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

/// Names and folder of files before they are copied into the project.
struct AddAssetsSheet: View {
    private struct Item: Identifiable {
        let id = UUID()
        let file: URL
        var asset: NewAsset
    }

    @Environment(FlutterCodeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var items: [Item]
    @State private var folder = ""
    @State private var withConstants = true
    @State private var makesSmaller = false

    init(files: [URL]) {
        _items = State(initialValue: files.map { Item(file: $0, asset: NewAsset(file: $0)) })
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    ForEach($items) { $item in
                        HStack(spacing: Spacing.medium) {
                            AssetThumbnail(source: item.asset.kind.canBeDrawn ? .file(item.file, .distantPast) : nil, symbol: item.asset.kind.symbol, size: 32)
                            TextField("Name", text: $item.asset.name).labelsHidden()
                            Text("." + item.asset.fileExtension.lowercased()).foregroundStyle(.secondary)
                            if items.count > 1 {
                                Button("Leave Out", systemImage: "xmark") { items.removeAll { $0.id == item.id } }.labelStyle(.iconOnly).buttonStyle(.borderless)
                            }
                        }
                    }
                } footer: {
                    if let name = items.first.map({ DartName.snakeCase($0.asset.name) }), !name.isEmpty {
                        Text(withConstants ? "Saved as \(name), used as \(store.assetHome?.className ?? "").\(DartName.camelCase(name))" : "Saved as \(name)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section {
                    FolderField(folder: $folder)
                    Toggle("Add constants to \(store.assetHome?.file ?? "the code")", isOn: $withConstants)
                    if items.contains(where: { ["png", "jpg", "jpeg", "heic", "bmp"].contains($0.asset.fileExtension.lowercased()) }) {
                        Toggle("Make pictures smaller (WebP)", isOn: $makesSmaller)
                    }
                    if items.contains(where: { $0.asset.kind == .font }) {
                        Text("Flutter also needs an entry for a font under “fonts” in pubspec.yaml. Add it by hand.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            SheetButtons(isBusy: store.isWorking) {
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Add") { Task { if await store.add(items.map(\.asset), to: folder, withConstants: withConstants, makesSmaller: makesSmaller) { dismiss() } } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(items.isEmpty || folder.isEmpty || store.isWorking)
            }
        }
        .frame(width: 480, height: min(360 + CGFloat(items.count) * 40, 560))
        .onAppear { folder = store.code.usualFolder(for: items.first?.asset.kind ?? .other) }
    }
}

/// Finds icons, pictures and animations, and adds them without a detour over the Downloads folder.
struct OnlineAssetsSheet: View {
    private enum Tab: String, CaseIterable {
        case icons = "Icons", pictures = "Pictures", animations = "Animations", link = "Link"

        var source: OnlineAssetSource? {
            switch self {
            case .icons: .icons
            case .pictures: .pictures
            case .animations: .animations
            case .link: nil
            }
        }
    }

    @Environment(FlutterCodeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var tab = Tab.icons
    @State private var words = ""
    @State private var family = IconFamily.all
    @State private var needsNoCredit = true
    @State private var color = Color.black
    @State private var folder = ""
    @State private var results: [OnlineAsset] = []
    @State private var selection: OnlineAsset.ID?
    @State private var problem: String?
    @State private var hasSearched = false
    @State private var isBusy = false
    @State private var work: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: Spacing.medium) {
                Picker("Kind", selection: $tab) { ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden()
                HStack(spacing: Spacing.small) {
                    PageSearchField(prompt: tab == .link ? "https://…" : "What do you need? For example: home", text: $words).onSubmit(start)
                    Button(tab == .link ? "Download" : "Search", action: start).disabled(isBusy || words.isEmpty)
                }
                options
            }
            .padding(Spacing.large)
            Divider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            if let problem { ProblemLabel(text: problem).padding(Spacing.medium) }
            Divider()
            HStack { FolderField(folder: $folder) }.padding([.horizontal, .top], Spacing.large)
            SheetButtons(isBusy: isBusy || store.isWorking) {
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                if tab != .link {
                    Button("Add") { if let asset = results.first(where: { $0.id == selection }) { add(asset) } }
                        .buttonStyle(.borderedProminent)
                        .disabled(selection == nil || isBusy || store.isWorking || folder.isEmpty)
                }
            }
        }
        .frame(width: 640, height: 560)
        .onAppear(perform: chooseFolder)
        .onChange(of: tab) {
            work?.cancel()
            (results, selection, problem, hasSearched) = ([], nil, nil, false)
            chooseFolder()
            if tab != .link, !words.isEmpty, !words.hasPrefix("http") { start() }
        }
        .onChange(of: family) { if hasSearched { start() } }
        .onChange(of: needsNoCredit) { if hasSearched { start() } }
        .onDisappear { work?.cancel() }
    }

    @ViewBuilder
    private var options: some View {
        switch tab {
        case .icons:
            HStack {
                Picker("Family", selection: $family) { ForEach(IconFamily.allCases) { Text($0.rawValue).tag($0) } }.fixedSize()
                Spacer()
                ColorPicker("Color", selection: $color, supportsOpacity: false)
                if !projectColors.isEmpty {
                    Menu("From the App") {
                        ForEach(projectColors) { item in Button(item.constant) { if let value = item.value { color = Color(argb: value) } } }
                    }
                    .fixedSize()
                }
            }
        case .pictures:
            Toggle("Only pictures that need no credit", isOn: $needsNoCredit).frame(maxWidth: .infinity, alignment: .leading)
        case .animations, .link: EmptyView()
        }
    }

    private var projectColors: [FlutterColor] { Array(store.code.colors.lazy.filter { $0.value != nil }.prefix(40)) }

    @ViewBuilder
    private var content: some View {
        if tab == .link {
            ContentUnavailableView("Add from a link", systemImage: "link", description: Text("Paste the address of a picture, SVG, Lottie file or sound. It is added to the folder below."))
        } else if results.isEmpty {
            if isBusy {
                ProgressView()
            } else if hasSearched, problem == nil {
                ContentUnavailableView("Nothing found", systemImage: "magnifyingglass", description: Text("Try an English word."))
            } else {
                ContentUnavailableView(tab.rawValue, systemImage: "globe", description: Text(about))
            }
        } else {
            let hex = color.hex
            VStack(spacing: 0) {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: tab == .icons ? 72 : 120), spacing: Spacing.small)], spacing: Spacing.small) {
                        ForEach(results) { tile($0, hex: hex) }
                    }
                    .padding(Spacing.medium)
                }
                if let asset = results.first(where: { $0.id == selection }) {
                    HStack {
                        Text(asset.name).lineLimit(1)
                        Text(asset.credit ?? "").foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        if let page = asset.page { Link("License", destination: page) }
                    }
                    .font(.caption)
                    .padding(.horizontal, Spacing.large)
                    .padding(.vertical, Spacing.small)
                }
            }
        }
    }

    private var about: String {
        switch tab {
        case .icons: "More than 200,000 free icons from Iconify, saved as SVG in the color you choose."
        case .pictures: "Free photos and drawings from Openverse."
        case .animations: "Free Lottie animations from LottieFiles."
        case .link: ""
        }
    }

    private func tile(_ asset: OnlineAsset, hex: String) -> some View {
        let source: AssetThumbnail.Source? = if case let .icon(svg) = asset.content { .svg(OnlineAssetClient.painted(svg, color: hex)) } else { asset.preview.map { .online($0) } }
        return Button { selection = asset.id } label: {
            AssetThumbnail(source: source, symbol: tab == .animations ? "play.circle" : "photo", size: tab == .icons ? 60 : 108)
                .padding(4)
                .background(selection == asset.id ? AnyShapeStyle(.tint.opacity(0.3)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 9))
                .overlay { if selection == asset.id { RoundedRectangle(cornerRadius: 9).strokeBorder(.tint, lineWidth: 2) } }
        }
        .buttonStyle(.plain)
        .help([asset.name, asset.credit].compactMap(\.self).joined(separator: "\n"))
        .accessibilityLabel(asset.name)
        .accessibilityAddTraits(selection == asset.id ? .isSelected : [])
        .simultaneousGesture(TapGesture(count: 2).onEnded { add(asset) })
    }

    private func chooseFolder() {
        let kind: FlutterAsset.Kind = switch tab {
        case .icons: .vector
        case .pictures, .link: .image
        case .animations: .animation
        }
        folder = store.code.usualFolder(for: kind)
    }

    /// Only the newest search counts.
    private func start() {
        let text = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        run {
            guard let source = tab.source else {
                let asset = try await OnlineAssetClient().download(from: text)
                try Task.checkCancellation()
                if await store.add([asset], to: folder, withConstants: true, makesSmaller: false) { words = "" }
                return
            }
            (results, selection) = ([], nil)
            let found = try await OnlineAssetClient().search(text, in: source, family: family, needsNoCredit: needsNoCredit)
            try Task.checkCancellation()
            (results, hasSearched) = (found, true)
        }
    }

    private func add(_ asset: OnlineAsset) {
        guard !isBusy, !store.isWorking, !folder.isEmpty else { return }
        let hex = color.hex
        run {
            let file = try await OnlineAssetClient().content(of: asset, color: hex)
            try Task.checkCancellation()
            _ = await store.add([file], to: folder, withConstants: true, makesSmaller: false)
        }
    }

    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        work?.cancel()
        (isBusy, problem) = (true, nil)
        work = Task {
            do { try await action() } catch { if !Task.isCancelled { problem = error.localizedDescription } }
            if !Task.isCancelled {
                isBusy = false
                if problem == nil { problem = store.problem }
            }
        }
    }
}

// MARK: - Parts

/// A folder of the project, or a new one.
private struct FolderField: View {
    @Binding var folder: String
    @Environment(FlutterCodeStore.self) private var store

    var body: some View {
        LabeledContent("Folder") {
            HStack(spacing: Spacing.small) {
                TextField("Folder", text: $folder, prompt: Text("assets/images")).labelsHidden().textFieldStyle(.roundedBorder).frame(minWidth: 180)
                Menu("Choose") {
                    ForEach(folders, id: \.self) { name in Button(name) { folder = name } }
                }
                .fixedSize()
            }
        }
        .help("A folder that does not exist yet is created and added to pubspec.yaml")
    }

    private var folders: [String] { Set(store.code.folders + ["assets/images", "assets/icons", "assets/animations", "assets/audios"]).sorted() }
}

private struct SheetButtons<Buttons: View>: View {
    let isBusy: Bool
    @ViewBuilder let buttons: Buttons

    var body: some View {
        HStack {
            if isBusy { ProgressView().controlSize(.small) }
            Spacer()
            buttons
        }
        .padding(Spacing.large)
    }
}

extension Color {
    /// From `0xAARRGGBB`, as Flutter writes it.
    init(argb: UInt32) {
        func part(_ shift: UInt32) -> Double { Double((argb >> shift) & 0xFF) / 255 }
        self.init(.sRGB, red: part(16), green: part(8), blue: part(0), opacity: part(24))
    }

    var argb: UInt32 {
        guard let color = NSColor(self).usingColorSpace(.sRGB) else { return 0xFF00_0000 }
        func part(_ value: CGFloat, _ shift: UInt32) -> UInt32 { UInt32((min(max(value, 0), 1) * 255).rounded()) << shift }
        return part(color.alphaComponent, 24) | part(color.redComponent, 16) | part(color.greenComponent, 8) | part(color.blueComponent, 0)
    }

    /// Such as `#1447E6`.
    var hex: String { "#" + String(format: "%06X", argb & 0xFF_FFFF) }
}
