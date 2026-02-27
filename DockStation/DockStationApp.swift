import SwiftUI

/// Dock Station — macOS menu bar app for monitoring local services
///
/// Architecture:
/// - MenuBarExtra (.window style) → compact popover for quick glance
/// - Window ("Dashboard") → full detail view with monitoring
/// - Settings → port range, scan interval, notifications, appearance
/// - Dashboard auto-opens on launch with Dock icon visible
@main
struct DockStationApp: App {
    @State private var viewModel = ServiceListViewModel()
    @Environment(\.openWindow) private var openWindow

    init() {
        // Defer NSApp calls — NSApp is nil during App.init() in SwiftUI lifecycle
        DispatchQueue.main.async {
            // Read saved Dock icon preference (default: false = menu bar only)
            let showDock = UserDefaults.standard.bool(forKey: "showDockIcon")
            NSApp?.setActivationPolicy(showDock ? .regular : .accessory)

            // Apply saved appearance (Light/Dark/System)
            let modeRaw = UserDefaults.standard.string(forKey: "appearanceMode") ?? "system"
            if let mode = AppearanceMode(rawValue: modeRaw) {
                mode.apply()
            }

            // Request notification permission on launch
            NotificationService.shared.requestPermission()
        }
    }

    var body: some Scene {
        // MARK: - MenuBar Popover (Primary Surface)
        MenuBarExtra("Dock Station", systemImage: "antenna.radiowaves.left.and.right") {
            MenuBarView(viewModel: viewModel)
        }
        .menuBarExtraStyle(.window)

        // MARK: - Dashboard Window (auto-opens on launch)
        Window("Dock Station Dashboard", id: "dashboard") {
            DashboardView(viewModel: viewModel)
                .onAppear {
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
        .defaultSize(width: 640, height: 480)
        .defaultLaunchBehavior(.presented)

        // MARK: - Settings (⌘,)
        Settings {
            SettingsView()
        }
    }
}
