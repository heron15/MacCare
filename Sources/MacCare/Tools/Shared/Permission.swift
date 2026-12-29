// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AVFoundation
import AppKit
import MacCareCore
import SwiftUI

enum Permission {
    /// `typing` is the Accessibility permission too, explained for tools that follow what is typed.
    case screenRecording, accessibility, typing, microphone, camera, clipboard

    var explanation: String {
        switch self {
        case .screenRecording: "Allow MacCare to record the screen. macOS then asks you to reopen MacCare."
        case .accessibility: "Allow Accessibility to paste directly. Without it, MacCare only copies and you press ⌘V."
        case .typing: "Allow Accessibility so MacCare can notice a shortcut you type and replace it with its text."
        case .microphone: "Allow the microphone to record your voice."
        case .camera: "Allow the camera to show yourself in the recording."
        case .clipboard: "Set MacCare to Always Allow for pasting from other apps, so macOS does not ask for every copy."
        }
    }

    @MainActor
    var isGranted: Bool {
        switch self {
        case .screenRecording: ScreenCapturer.hasPermission
        case .accessibility, .typing: AXIsProcessTrusted()
        case .microphone: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        case .camera: AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        case .clipboard: if #available(macOS 15.4, *) { NSPasteboard.general.accessBehavior == .alwaysAllow } else { true }
        }
    }

    /// Asks through the system prompt where one exists, otherwise opens the right settings page.
    @MainActor
    func request() async {
        switch self {
        case .screenRecording:
            Self.requestScreenRecording()
            SystemSettingsLink.screenRecording.open()
        case .accessibility, .typing:
            Self.forgetOldEntry(of: .accessibility)
            // Puts MacCare in the list, so it only has to be turned on there.
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
            SystemSettingsLink.accessibility.open()
        case .clipboard: SystemSettingsLink.clipboard.open()
        case .microphone: await requestCapture(.audio, settings: .microphone)
        case .camera: await requestCapture(.video, settings: .camera)
        }
    }

    /// Shows the system prompt, also when an earlier version of MacCare left an entry that no longer counts.
    @MainActor
    static func requestScreenRecording() {
        forgetOldEntry(of: .screenRecording)
        ScreenCapturer.requestPermission()
    }

    /// Permissions whose old entry was removed.
    @MainActor private static let forgotten = Preference(key: "permissions.forgotten", defaultValue: [OldPermission.Service]())

    /// Happens once for each permission. Screen Recording only counts after a restart of the app,
    /// so doing it again could remove what the user has just turned on.
    @MainActor
    private static func forgetOldEntry(of service: OldPermission.Service) {
        let done = forgotten.load()
        let isGranted = switch service {
        case .screenRecording: Permission.screenRecording.isGranted
        case .accessibility: Permission.accessibility.isGranted
        }
        guard !isGranted, !done.contains(service), let bundleID = Bundle.main.bundleIdentifier,
              OldPermission(bundleID: bundleID).forget(service) else { return }
        forgotten.save(done + [service])
    }

    @MainActor
    private func requestCapture(_ type: AVMediaType, settings: SystemSettingsLink) async {
        if AVCaptureDevice.authorizationStatus(for: type) == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: type)
        } else {
            settings.open()
        }
    }
}

/// Says what a missing permission is for, with a button that asks for it.
struct PermissionNotice: View {
    let permission: Permission

    var body: some View {
        HStack {
            Label(permission.explanation, systemImage: "lock").fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Allow…") { Task { await permission.request() } }
        }
    }
}

/// Alerts for tools that may run while no MacCare window is open.
@MainActor
enum ToolAlert {
    /// Asks for the permission when it is missing.
    static func canSeeScreen() -> Bool {
        if Permission.screenRecording.isGranted { return true }
        Permission.requestScreenRecording()
        show("MacCare cannot see the screen yet", Permission.screenRecording.explanation, permission: .screenRecording)
        return false
    }

    static func show(_ title: String, _ detail: String, permission: Permission? = nil) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        if permission != nil { alert.addButton(withTitle: "Open Settings") }
        alert.addButton(withTitle: permission == nil ? "OK" : "Cancel")
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn, let permission else { return }
        Task { await permission.request() }
    }
}
