// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

extension View {
    /// Confirmation and result messages for stopping processes. Attach once per window.
    func processActionPrompts() -> some View { modifier(ProcessActionPrompts()) }
}

private struct ProcessActionPrompts: ViewModifier {
    @Environment(ProcessActionStore.self) private var actions

    func body(content: Content) -> some View {
        @Bindable var actions = actions
        content
            .alert(title, isPresented: isPresent($actions.pending), presenting: actions.pending) { request in
                Button(request.mode == .force ? "Force Quit" : "Quit", role: .destructive) {
                    Task { await actions.confirm(request) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { request in
                Text(explanation(for: request))
            }
            .alert(actions.message?.title ?? "", isPresented: isPresent($actions.message), presenting: actions.message) { _ in
                Button("OK") {}
            } message: { Text($0.detail) }
    }

    private var title: String {
        guard let request = actions.pending else { return "" }
        let name = [request.group.name, request.group.projectName.map { "(\($0))" }].compactMap(\.self).joined(separator: " ")
        return request.mode == .force ? "Force quit \(name)?" : "Quit \(name)?"
    }

    private func explanation(for request: TerminationRequest) -> String {
        if request.mode == .force { return "It stops immediately and unsaved work is lost." }
        return request.group.kind == .app ? "The app may ask you to save your work." : request.group.explanation
    }

    private func isPresent<T: Sendable>(_ value: Binding<T?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}
