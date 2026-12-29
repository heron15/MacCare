// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import Observation

/// Open ports of the user's programs. Reads them only while the page or the menu bar window is visible.
@MainActor
@Observable
final class PortsStore {
    private(set) var ports: [ListeningPort] = []
    private(set) var hasLoaded = false
    /// This Mac's address in the local network. Nil without a network.
    private(set) var networkAddress: String?

    @ObservationIgnored private let scanner = PortScanner()

    func watch() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: .seconds(3), tolerance: .seconds(1))
        }
    }

    func refresh() async {
        let new = await scanner.scan()
        guard !Task.isCancelled else { return }
        // Setting the same value again would redraw the list for nothing.
        if new != ports { ports = new }
        let address = LocalAddress.current()
        if address != networkAddress { networkAddress = address }
        hasLoaded = true
    }
}
