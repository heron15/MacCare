// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

enum ConverterID: HubItem, CaseIterable {
    case pdfToImage, imageToPDF, mergePDF, splitPDF, sheetToPDF
    case compressVideo, cutVideo, videoToGIF, videoToSound

    static let documents: [ConverterID] = [.pdfToImage, .imageToPDF, .mergePDF, .splitPDF, .sheetToPDF]
    static let videos: [ConverterID] = [.compressVideo, .cutVideo, .videoToGIF, .videoToSound]

    var id: Self { self }

    var title: String {
        switch self {
        case .pdfToImage: "PDF to Image"
        case .imageToPDF: "Image to PDF"
        case .mergePDF: "Merge PDF"
        case .splitPDF: "Split PDF"
        case .sheetToPDF: "Excel to PDF"
        case .compressVideo: "Smaller Video"
        case .cutVideo: "Cut Video"
        case .videoToGIF: "Video to GIF"
        case .videoToSound: "Video to Sound"
        }
    }

    var summary: String {
        switch self {
        case .pdfToImage: "Save the pages of a PDF as pictures."
        case .imageToPDF: "Put photos or scans into one PDF."
        case .mergePDF: "Put several PDFs and pictures into one PDF."
        case .splitPDF: "Take pages out of a PDF, or save each page on its own."
        case .sheetToPDF: "Save Excel and CSV tables as a PDF or as pictures."
        case .compressVideo: "Make a video small enough to send, such as a screen recording."
        case .cutVideo: "Keep one part of a video, without losing quality."
        case .videoToGIF: "Turn a short part of a video into a GIF that plays anywhere."
        case .videoToSound: "Save the sound of a video as an audio file."
        }
    }

    var symbol: String {
        switch self {
        case .pdfToImage: "photo"
        case .imageToPDF: "doc.richtext"
        case .mergePDF: "doc.on.doc"
        case .splitPDF: "scissors"
        case .sheetToPDF: "tablecells"
        case .compressVideo: "arrow.down.right.and.arrow.up.left"
        case .cutVideo: "timeline.selection"
        case .videoToGIF: "photo.stack"
        case .videoToSound: "waveform"
        }
    }

    var tint: Color {
        switch self {
        case .pdfToImage: .pink
        case .imageToPDF: .red
        case .mergePDF: .indigo
        case .splitPDF: .orange
        case .sheetToPDF: .green
        case .compressVideo: .blue
        case .cutVideo: .purple
        case .videoToGIF: .teal
        case .videoToSound: .brown
        }
    }

    /// Other words people search for.
    var keywords: String {
        switch self {
        case .pdfToImage: "convert png jpeg jpg picture pages"
        case .imageToPDF: "convert photo scan jpg png picture"
        case .mergePDF: "combine join documents"
        case .splitPDF: "extract pages separate"
        case .sheetToPDF: "convert xlsx csv spreadsheet table image"
        case .compressVideo: "compress shrink reduce mp4 mov hevc 720p 1080p recording"
        case .cutVideo: "trim clip shorten mp4 mov"
        case .videoToGIF: "convert animation animated mp4 mov"
        case .videoToSound: "extract audio m4a music voice"
        }
    }
}

struct ConverterView: View {
    @Environment(AppRouter.self) private var router
    @Environment(ConverterStore.self) private var store

    var body: some View {
        HubView(
            title: AppSection.converter.title,
            sections: [HubSection(title: "Documents", items: ConverterID.documents), HubSection(title: "Video", items: ConverterID.videos)],
            selection: Bindable(router).converterPage, badge: badge
        ) { page in
            switch page {
            case .pdfToImage: PDFToImageView()
            case .imageToPDF: CombineView(store: store.pictures, isForPictures: true)
            case .mergePDF: CombineView(store: store.merge, isForPictures: false)
            case .splitPDF: SplitPDFView()
            case .sheetToPDF: SheetToPDFView()
            case .compressVideo: CompressVideoView()
            case .cutVideo: CutVideoView()
            case .videoToGIF: VideoToGIFView()
            case .videoToSound: VideoToSoundView()
            }
        }
    }

    /// Work goes on while another page is open.
    private func badge(_ page: ConverterID) -> HubBadge? {
        let isWorking = switch page {
        case .pdfToImage: store.pdfImages.isWorking
        case .imageToPDF: store.pictures.isWorking
        case .mergePDF: store.merge.isWorking
        case .splitPDF: store.splits.isWorking
        case .sheetToPDF: store.sheets.isWorking
        case .compressVideo: store.videos.isWorking
        case .cutVideo: store.cuts.isWorking
        case .videoToGIF: store.gifs.isWorking
        case .videoToSound: store.sounds.isWorking
        }
        return isWorking ? HubBadge(text: "Working", status: .good) : nil
    }
}
