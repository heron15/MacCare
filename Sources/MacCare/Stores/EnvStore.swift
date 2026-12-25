// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import Observation

/// Compares two `.env` files of a project. Holds the names of variables, never their values.
@MainActor
@Observable
final class EnvStore {
    private(set) var folder: String?
    private(set) var files: [String] = []
    private(set) var comparison: EnvComparison?
    private(set) var problem: String?
    var template: String?
    var file: String?

    func open(_ folder: String) {
        self.folder = folder
        files = EnvFile.files(in: folder)
        let isTemplate = { (path: String) in ["example", "sample", "template", "dist"].contains { path.hasSuffix($0) } }
        template = files.first(where: isTemplate) ?? files.first
        file = files.first { $0 != template && !isTemplate($0) } ?? files.first { $0 != template }
    }

    func compare() async {
        comparison = nil
        problem = nil
        guard let template, let file else { return }
        do {
            async let needed = EnvFile.read(template)
            async let own = EnvFile.read(file)
            let result = EnvComparison(template: try await needed, file: try await own)
            if !Task.isCancelled { comparison = result }
        } catch {
            if !Task.isCancelled { problem = error.localizedDescription }
        }
    }
}
