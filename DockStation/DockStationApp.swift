import SwiftUI

/// Dock Station — macOS menu bar app for monitoring local services
///
/// Architecture:
/// - MenuBarExtra (.window style) → compact popover for quick glance
/// - Window ("Dashboard") → full detail view with monitoring
/// - Settings → port range, scan interval, notifications
/// - LSUIElement = YES → no dock icon (menu bar app only)
@main
struct DockStationApp: App {
    @StateObject private var viewModel = ServiceListViewModel()

    init() {
        // Request notification permission on launch
        NotificationService.shared.requestPermission()
    }

    var body: some Scene {
        // MARK: - MenuBar Popover (Primary Surface)
        MenuBarExtra("Dock Station", systemImage: "antenna.radiowaves.left.and.right") {
            MenuBarView(viewModel: viewModel)
        }
        .menuBarExtraStyle(.window)

        // MARK: - Dashboard Window (Secondary Surface)
        Window("Dock Station Dashboard", id: "dashboard") {
            DashboardView(viewModel: viewModel)
        }
        .defaultSize(width: 640, height: 480)

        // MARK: - Settings (⌘,)
        Settings {
            SettingsView()
        }
    }
}
