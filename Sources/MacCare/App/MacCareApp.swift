// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import SwiftUI

@main
struct MacCareApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    private var environment: AppEnvironment { delegate.environment }

    var body: some Scene {
        Window("MacCare", id: WindowID.main) {
            RootView()
                .appEnvironment(environment)
        }
        .defaultSize(width: 980, height: 640)
        .windowToolbarStyle(.unified)
        .commands {
            AboutCommands(router: environment.router)
            QuitCommands(settings: environment.settings)
        }

        MenuBarExtra {
            MenuBarView()
                .appEnvironment(environment)
        } label: {
            MenuBarLabel(monitor: environment.monitor, recorder: environment.tools.recorder)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .appEnvironment(environment)
        }
    }
}

enum WindowID {
    static let main = "main"
}
