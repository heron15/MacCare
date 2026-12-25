// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Calls closures while it reads an XML file, so large sheets are never in memory as a tree.
final class XMLEvents: NSObject, XMLParserDelegate {
    private let onStart: (String, [String: String]) -> Void
    private let onEnd: (String, String) -> Void
    private var text = ""
    private var count = 0
    private var isCancelled = false

    private init(onStart: @escaping (String, [String: String]) -> Void, onEnd: @escaping (String, String) -> Void) {
        self.onStart = onStart
        self.onEnd = onEnd
    }

    /// `onEnd` gets the text since the last tag.
    static func read(_ data: Data, onStart: @escaping (String, [String: String]) -> Void, onEnd: @escaping (String, String) -> Void = { _, _ in }) throws {
        let events = XMLEvents(onStart: onStart, onEnd: onEnd)
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.delegate = events
        let isComplete = parser.parse()
        if events.isCancelled { throw CancellationError() }
        guard isComplete else { throw TextToolError("This file is damaged.") }
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        count += 1
        if count.isMultiple(of: 4096), Task.isCancelled {
            isCancelled = true
            parser.abortParsing()
            return
        }
        onStart(name, attributes)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        onEnd(name, text)
        text = ""
    }
}
