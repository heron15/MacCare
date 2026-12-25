// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct ToolboxView: View {
    @Environment(ToolboxStore.self) private var store

    var body: some View {
        @Bindable var store = store
        VStack(spacing: Spacing.medium) {
            ViewThatFits(in: .horizontal) {
                picker.pickerStyle(.segmented).fixedSize()
                picker.pickerStyle(.menu).fixedSize()
            }
            page.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(Spacing.medium)
    }

    private var picker: some View {
        Picker("Tool", selection: Bindable(store).tool) {
            ForEach(ToolboxTool.allCases) { Text($0.title).tag($0) }
        }
        .labelsHidden()
    }

    @ViewBuilder
    private var page: some View {
        @Bindable var store = store
        switch store.tool {
        case .json:
            ConversionPane(text: $store.json.text, input: store.json, hint: "Paste JSON here", convert: { try JSONValue(parsing: $0.text).text(style: $0.style, sortsKeys: $0.sortsKeys) }) {
                Picker("Indent", selection: $store.json.style) {
                    Text("2 spaces").tag(JSONValue.Style.twoSpaces)
                    Text("4 spaces").tag(JSONValue.Style.fourSpaces)
                    Text("Tabs").tag(JSONValue.Style.tabs)
                    Text("Smallest").tag(JSONValue.Style.compact)
                }
                .labelsHidden().fixedSize()
                Toggle("Sort keys", isOn: $store.json.sortsKeys)
            }
        case .models:
            ConversionPane(text: $store.models.text, input: store.models, hint: "Paste a JSON answer of your API here", convert: { try ModelGenerator.generate($0.text, name: $0.name, language: $0.language) }) {
                TextField("Name", text: $store.models.name, prompt: Text("Class name")).textFieldStyle(.roundedBorder).frame(width: 110)
                Picker("Language", selection: $store.models.language) { ForEach(ModelGenerator.Language.allCases) { Text($0.rawValue).tag($0) } }
                    .labelsHidden().fixedSize()
            }
        case .base64:
            ConversionPane(text: $store.base64.text, input: store.base64, hint: "Text or Base64", convert: { $0.decodes ? try TextConverter.decodeBase64($0.text) : TextConverter.base64($0.text, isURLSafe: $0.isURLSafe) }) {
                if !store.base64.decodes { Toggle("For URLs", isOn: $store.base64.isURLSafe) }
                DirectionPicker(decodes: $store.base64.decodes)
            }
        case .url:
            ConversionPane(text: $store.url.text, input: store.url, hint: "Text or part of a URL", convert: { $0.decodes ? try TextConverter.decodeURL($0.text) : TextConverter.encodeURL($0.text) }) {
                DirectionPicker(decodes: $store.url.decodes)
            }
        case .jwt: TokenPane()
        case .time: TimePane()
        case .hash: HashPane()
        case .uuid: UUIDPane()
        case .regex: RegexPane()
        }
    }
}

private struct DirectionPicker: View {
    @Binding var decodes: Bool

    var body: some View {
        Picker("Direction", selection: $decodes) {
            Text("Encode").tag(false)
            Text("Decode").tag(true)
        }
        .pickerStyle(.segmented).labelsHidden().fixedSize()
    }
}

/// Runs a conversion after a short pause in typing, away from the main thread.
private struct LiveResult<Input: Equatable & Sendable, Output: Sendable>: ViewModifier {
    let input: Input
    @Binding var result: Result<Output, any Error>?
    let convert: @Sendable (Input) throws -> Output

    func body(content: Content) -> some View {
        content.task(id: input) {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let input = input
            let convert = convert
            let new: Result<Output, any Error>
            do { new = .success(try await inBackground { try convert(input) }) } catch { new = .failure(error) }
            if !Task.isCancelled { result = new }
        }
    }
}

/// Input on one side and the converted text on the other.
private struct ConversionPane<Input: Equatable & Sendable, Options: View>: View {
    @Binding var text: String
    let input: Input
    let hint: String
    let convert: @Sendable (Input) throws -> String
    @ViewBuilder let options: Options
    @State private var result: Result<String, any Error>?

    var body: some View {
        AdaptivePair {
            CodePane(title: "Input", text: $text, hint: hint) { InputActions(text: $text) }
        } second: {
            VStack(alignment: .leading, spacing: Spacing.small) {
                CodePane(title: "Result", text: .constant(output), isEditable: false) {
                    options
                    CopyButton(text: output)
                }
                if !text.isEmpty, case let .failure(error) = result { ProblemLabel(text: error.localizedDescription) }
            }
        }
        .modifier(LiveResult(input: input, result: $result, convert: convert))
    }

    private var output: String {
        if !text.isEmpty, case let .success(output) = result { output } else { "" }
    }
}

private struct InputActions: View {
    @Binding var text: String

    var body: some View {
        Button("Paste") { text = NSPasteboard.general.string(forType: .string) ?? text }
        Button("Clear") { text = "" }.disabled(text.isEmpty)
    }
}

/// Values with a name, each with a copy button.
private struct ValueRows: View {
    let rows: [TextConverter.Row]

    var body: some View {
        ForEach(rows) { row in
            LabeledContent(row.title) {
                HStack(alignment: .firstTextBaseline) {
                    Text(row.value).monospaced().textSelection(.enabled).multilineTextAlignment(.trailing)
                    CopyButton(text: row.value).labelStyle(.iconOnly).buttonStyle(.borderless)
                }
            }
        }
    }
}

// MARK: - Tools with their own layout

private struct TokenPane: View {
    @Environment(ToolboxStore.self) private var store
    @State private var result: Result<TextConverter.Token, any Error>?

    var body: some View {
        @Bindable var store = store
        AdaptivePair {
            CodePane(title: "Token", text: $store.token, hint: "Paste a JWT here") { InputActions(text: $store.token) }
        } second: {
            VStack(alignment: .leading, spacing: Spacing.small) {
                if !store.token.isEmpty, case let .success(token) = result {
                    CodePane(title: "Payload", text: .constant(token.payload), isEditable: false) { CopyButton(text: token.payload) }
                    CodePane(title: "Header", text: .constant(token.header), isEditable: false) {}.frame(maxHeight: 130)
                    if let date = token.expires {
                        StatusLabel(
                            text: (date < .now ? "Expired " : "Valid until ") + date.formatted(date: .abbreviated, time: .standard),
                            status: date < .now ? .critical : .good
                        )
                    }
                    Text("The signature is not checked.").font(.caption).foregroundStyle(.secondary)
                } else {
                    CodePane(title: "Payload", text: .constant(""), isEditable: false) {}
                    if !store.token.isEmpty, case let .failure(error) = result { ProblemLabel(text: error.localizedDescription) }
                }
            }
        }
        .modifier(LiveResult(input: store.token, result: $result) { try TextConverter.decodeJWT($0) })
    }
}

private struct TimePane: View {
    @Environment(ToolboxStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                HStack {
                    TextField("Time", text: $store.time, prompt: Text("1767225600 or 2026-01-01T00:00:00Z")).monospaced()
                    Button("Now") { store.time = String(Int(Date.now.timeIntervalSince1970)) }
                }
            }
            if !store.time.isEmpty {
                Section {
                    switch Result(catching: { try TextConverter.date(from: store.time) }) {
                    case let .success(date): ValueRows(rows: TextConverter.describe(date))
                    case let .failure(error): ProblemLabel(text: error.localizedDescription)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct HashPane: View {
    @Environment(ToolboxStore.self) private var store
    @State private var result: Result<[TextConverter.Row], any Error>?

    var body: some View {
        @Bindable var store = store
        VStack(spacing: 0) {
            CodePane(title: "Text", text: $store.hash, hint: "Text to hash") { InputActions(text: $store.hash) }.frame(minHeight: 100, maxHeight: 200)
            Form {
                if !store.hash.isEmpty, case let .success(rows) = result { ValueRows(rows: rows) }
            }
            .formStyle(.grouped)
        }
        .modifier(LiveResult(input: store.hash, result: $result) { TextConverter.hashes(of: $0) })
    }
}

private struct UUIDPane: View {
    @Environment(ToolboxStore.self) private var store

    var body: some View {
        @Bindable var store = store
        CodePane(title: "Random UUIDs, version 4", text: .constant(store.uuids.joined(separator: "\n")), isEditable: false) {
            Picker("Count", selection: $store.uuidCount) { ForEach([1, 5, 10, 50, 100], id: \.self) { Text($0.formatted()).tag($0) } }
                .labelsHidden().fixedSize()
            Button("New", systemImage: "arrow.clockwise", action: create)
            CopyButton(text: store.uuids.joined(separator: "\n"))
        }
        .onChange(of: store.uuidCount, create)
    }

    private func create() { store.uuids = TextConverter.uuids(count: store.uuidCount) }
}

private struct RegexPane: View {
    @Environment(ToolboxStore.self) private var store
    @State private var result: Result<RegexTester.Result, any Error>?

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack(spacing: Spacing.medium) {
                TextField("Pattern", text: $store.regex.pattern, prompt: Text(#"Pattern, such as (\w+)@(\w+)"#))
                    .textFieldStyle(.roundedBorder).monospaced().autocorrectionDisabled()
                Toggle("Ignore case", isOn: $store.regex.ignoresCase)
                Toggle("Dot matches lines", isOn: $store.regex.dotMatchesLines)
            }
            if !store.regex.pattern.isEmpty, case let .failure(error) = result { ProblemLabel(text: error.localizedDescription) }
            AdaptivePair {
                CodePane(title: "Text", text: $store.regex.text, hint: "Text to search", highlights: found.matches.map(\.range)) { InputActions(text: $store.regex.text) }
            } second: {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    HStack(spacing: Spacing.small) {
                        Text("^[\(found.matches.count) match](inflect: true)")
                        if found.isIncomplete { Tag(text: "Stopped early") }
                    }
                        .font(.subheadline).foregroundStyle(.secondary).frame(height: 22)
                    List(found.matches) { match in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(match.text.isEmpty ? "(empty)" : match.text).monospaced().lineLimit(3)
                            ForEach(Array(match.groups.enumerated()), id: \.offset) { index, group in
                                Text("\(index + 1): \(group ?? "–")").font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        .textSelection(.enabled)
                    }
                    .clipShape(.rect(cornerRadius: 8))
                }
            }
        }
        .modifier(LiveResult(input: store.regex, result: $result) { input in
            input.pattern.isEmpty ? .init() : try RegexTester.test(input.pattern, in: input.text, ignoresCase: input.ignoresCase, dotMatchesLines: input.dotMatchesLines)
        })
    }

    private var found: RegexTester.Result {
        if case let .success(found) = result { found } else { .init() }
    }
}
