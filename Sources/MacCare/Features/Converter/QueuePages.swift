// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI
import UniformTypeIdentifiers

struct PDFToImageView: View {
    @Environment(ConverterStore.self) private var store

    var body: some View {
        @Bindable var store = store
        QueuePage(queue: store.pdfImages, dropTitle: "Drop PDFs here", symbol: "doc.badge.plus", types: [.pdf], convert: store.savePDFImages) {
            Picker("Format", selection: $store.pdfImageOptions.format) { ForEach(store.formats) { Text($0.title).tag($0) } }
            ResolutionPicker(resolution: $store.pdfImageOptions.resolution)
            PagesField(text: $store.imagePages, prompt: "All")
            PasswordField(text: $store.password)
        }
    }
}

struct SplitPDFView: View {
    @Environment(ConverterStore.self) private var store

    var body: some View {
        @Bindable var store = store
        QueuePage(queue: store.splits, dropTitle: "Drop PDFs here", symbol: "doc.badge.plus", types: [.pdf], convert: store.split) {
            Picker("Save", selection: $store.splitOptions.mode) {
                Text("Each page as a PDF").tag(PDFSplitOptions.Mode.everyPage)
                Text("Chosen pages as one PDF").tag(PDFSplitOptions.Mode.chosenPages)
                Text("Each range as a PDF").tag(PDFSplitOptions.Mode.everyRange)
            }
            if store.splitOptions.mode != .everyPage { PagesField(text: $store.splitPages, prompt: "1-3, 5") }
            PasswordField(text: $store.password)
        }
    }
}

struct SheetToPDFView: View {
    /// Old `.xls` files are offered too, so they get a message that says what to do.
    private static let types = (SpreadsheetConverter.fileExtensions + ["xls"]).compactMap { UTType(filenameExtension: $0) }

    @Environment(ConverterStore.self) private var store

    var body: some View {
        @Bindable var store = store
        QueuePage(
            queue: store.sheets, dropTitle: "Drop Excel or CSV files here", symbol: "tablecells.badge.ellipsis", types: Self.types,
            footer: "MacCare draws the tables itself, with colors, borders and number formats. Charts, pictures and conditional colors are left out. Compare important documents with the original.",
            convert: store.saveSheets
        ) {
            Picker("Save as", selection: $store.sheetOptions.pictures) {
                Text("PDF").tag(ImageFormat?.none)
                ForEach(store.formats) { Text($0.title).tag(Optional($0)) }
            }
            if store.sheetOptions.pictures != nil { ResolutionPicker(resolution: $store.sheetOptions.resolution) }
            Picker("Paper", selection: $store.sheetOptions.paper) { ForEach(PaperSize.allCases) { Text($0.title).tag($0) } }
            Picker("Direction", selection: $store.sheetOptions.orientation) {
                Text("Automatic").tag(SpreadsheetOptions.Orientation.automatic)
                Text("Portrait").tag(SpreadsheetOptions.Orientation.portrait)
                Text("Landscape").tag(SpreadsheetOptions.Orientation.landscape)
            }
            Picker("Sheets", selection: $store.sheetOptions.onlyFirstSheet) {
                Text("All").tag(false)
                Text("Only the first").tag(true)
            }
            Toggle("Grid lines", isOn: $store.sheetOptions.showsGrid)
        }
    }
}

// MARK: - Shared parts

/// Files, options and a button that converts them one after another.
private struct QueuePage<Options: View>: View {
    let queue: FileQueue<ConversionResult>
    let dropTitle: String
    let symbol: String
    let types: [UTType]
    var footer: String?
    let convert: () -> Void
    @ViewBuilder let options: Options

    var body: some View {
        Form {
            Section {
                DropArea(title: dropTitle, detail: "The result is saved next to the original, which stays as it is.", symbol: symbol, types: types, onAdd: queue.add)
            }
            if !queue.entries.isEmpty {
                Section("Files") { ForEach(queue.entries) { ConversionRow(entry: $0, queue: queue) } }
            }
            Section { options.disabled(queue.isWorking) } header: { Text("Options") } footer: {
                if let footer { Text(footer).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .formStyle(.grouped)
        .bottomBar {
            if queue.isWorking {
                ProgressView().controlSize(.small)
                Text("^[\(queue.entries.count { $0.isWaiting } + 1) file](inflect: true) left")
            } else if !queue.entries.isEmpty {
                Text("^[\(queue.entries.count) file](inflect: true)")
            }
            Spacer()
            if queue.isWorking {
                Button("Stop", action: queue.stop)
            } else {
                Button("Clear", action: queue.clear).disabled(queue.entries.isEmpty)
            }
            Button("Convert", action: convert).buttonStyle(.borderedProminent).disabled(queue.isWorking || queue.entries.isEmpty)
        }
    }
}

private struct ConversionRow: View {
    let entry: FileQueue<ConversionResult>.Entry
    let queue: FileQueue<ConversionResult>

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(entry.file.lastPathComponent).lineLimit(1).truncationMode(.middle).help(entry.file.path)
                Spacer(minLength: Spacing.medium)
                switch entry.state {
                case .waiting, .failed: EmptyView()
                case .working: ProgressView().controlSize(.small)
                case let .done(result):
                    StatusLabel(text: result.fileCount == 1 ? result.output.lastPathComponent : "\(result.fileCount) files", status: .good)
                    FinderButton(file: result.output)
                }
                if !queue.isWorking {
                    Button("Remove from List", systemImage: "minus.circle") { queue.remove(entry.id) }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).help("Remove from the list. The file stays.")
                }
            }
            if case let .failed(message) = entry.state { ProblemLabel(text: message) }
            if let note = entry.output?.note { Text(note).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

private struct ResolutionPicker: View {
    @Binding var resolution: Int

    var body: some View {
        Picker("Sharpness", selection: $resolution) {
            Text("Screen (150 dpi)").tag(150)
            Text("Print (300 dpi)").tag(300)
            Text("Very sharp (600 dpi)").tag(600)
        }
    }
}

private struct PagesField: View {
    @Binding var text: String
    let prompt: String

    var body: some View {
        TextField("Pages", text: $text, prompt: Text(prompt)).help("Pages and ranges, such as 1-3, 5, 8-")
    }
}

struct PasswordField: View {
    @Binding var text: String

    var body: some View {
        LabeledContent("Password") {
            SecureField("Password", text: $text, prompt: Text("Only for protected PDFs"))
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 260)
        }
    }
}
