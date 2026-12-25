// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import Observation

enum ToolboxTool: String, CaseIterable, Identifiable {
    case json, models, jwt, base64, url, time, hash, uuid, regex

    var id: Self { self }

    var title: String {
        switch self {
        case .json: "JSON"
        case .models: "Models"
        case .jwt: "JWT"
        case .base64: "Base64"
        case .url: "URL"
        case .time: "Time"
        case .hash: "Hash"
        case .uuid: "UUID"
        case .regex: "Regex"
        }
    }
}

/// What was typed into the Text Toolbox. Kept while the app runs and never saved, because it can hold tokens and customer data.
@MainActor
@Observable
final class ToolboxStore {
    struct Format: Equatable, Sendable {
        var text = ""
        var style = JSONValue.Style.twoSpaces
        var sortsKeys = false
    }

    struct Models: Equatable, Sendable {
        var text = ""
        var name = ""
        var language = ModelGenerator.Language.dart
    }

    struct Coding: Equatable, Sendable {
        var text = ""
        var decodes = false
        var isURLSafe = false
    }

    struct Regex: Equatable, Sendable {
        var pattern = ""
        var text = ""
        var ignoresCase = false
        var dotMatchesLines = false
    }

    var tool = ToolboxTool.json
    var json = Format()
    var models = Models()
    var token = ""
    var base64 = Coding()
    var url = Coding()
    var time = ""
    var hash = ""
    var uuids = TextConverter.uuids(count: 5)
    var uuidCount = 5
    var regex = Regex()
}
