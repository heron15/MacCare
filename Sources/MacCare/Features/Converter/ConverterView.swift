// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

enum ConverterID: HubItem, CaseIterable {
    case pdfToImage, imageToPDF, mergePDF, splitPDF, sheetToPDF

    var id: Self { self }

    var title: String {
        switch self {
        case .pdfToImage: "PDF to Image"
        case .imageToPDF: "Image to PDF"
        case .mergePDF: "Merge PDF"
        case .splitPDF: "Split PDF"
        case .sheetToPDF: "Excel to PDF"
        }
    }

    var summary: String {
        switch self {
        case .pdfToImage: "Save the pages of a PDF as pictures."
        case .imageToPDF: "Put photos or scans into one PDF."
        case .mergePDF: "Put several PDFs and pictures into one PDF."
        case .splitPDF: "Take pages out of a PDF, or save each page on its own."
        case .sheetToPDF: "Save Excel and CSV tables as a PDF or as pictures."
        }
    }

    var symbol: String {
        switch self {
        case .pdfToImage: "photo"
        case .imageToPDF: "doc.richtext"
        case .mergePDF: "doc.on.doc"
        case .splitPDF: "scissors"
        case .sheetToPDF: "tablecells"
        }
    }

    var tint: Color {
        switch self {
        case .pdfToImage: .pink
        case .imageToPDF: .red
        case .mergePDF: .indigo
        case .splitPDF: .orange
        case .sheetToPDF: .green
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
        }
    }
}

struct ConverterView: View {
    @Environment(AppRouter.self) private var router
    @Environment(ConverterStore.self) private var store

    var body: some View {
        HubView(title: AppSection.converter.title, sections: [HubSection(items: ConverterID.allCases)], selection: Bindable(router).converterPage, badge: badge) { page in
            switch page {
            case .pdfToImage: PDFToImageView()
            case .imageToPDF: CombineView(store: store.pictures, isForPictures: true)
            case .mergePDF: CombineView(store: store.merge, isForPictures: false)
            case .splitPDF: SplitPDFView()
            case .sheetToPDF: SheetToPDFView()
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
        }
        return isWorking ? HubBadge(text: "Working", status: .good) : nil
    }
}
