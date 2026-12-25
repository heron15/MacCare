// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import PDFKit

/// What a conversion created.
public struct ConversionResult: Sendable, Equatable {
    /// A file, or a folder when there are several.
    public let output: URL
    public let fileCount: Int
    /// Something the user should know, such as content that was left out.
    public var note: String?
}

enum PDFReader {
    static func open(_ url: URL, password: String) throws -> PDFDocument {
        guard let document = PDFDocument(url: url) else { throw TextToolError("This is not a PDF, or it is damaged.") }
        if document.isLocked, !document.unlock(withPassword: password) {
            throw TextToolError(password.isEmpty ? "This PDF needs a password. Type it above and try again." : "The password is wrong.")
        }
        guard document.pageCount > 0 else { throw TextToolError("This PDF has no pages.") }
        return document
    }

    /// For taking pages out of a document, which its author can forbid.
    static func openForPages(_ url: URL, password: String) throws -> PDFDocument {
        let document = try open(url, password: password)
        if document.isEncrypted, !document.allowsDocumentAssembly, document.permissionsStatus != .owner, !document.unlock(withPassword: password) || document.permissionsStatus != .owner {
            throw TextToolError("The author of this PDF does not allow taking pages out of it.")
        }
        return document
    }
}
