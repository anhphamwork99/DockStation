import SwiftUI

/// Dock Station — macOS menu bar app for monitoring local services
///
/// Architecture:
/// - MenuBarExtra (.window style) → compact popover for quick glance
/// - Window ("Dashboard") → full detail view with monitoring
/// - Settings → port range, scan interval, notifications, appearance
/// - LSUIElement = YES → no dock icon by default (menu bar utility)
/// - "Show Dock Icon" setting → user can opt in to dock icon via setActivationPolicy(.regular)
@main
struct DockStationApp: App {
    @State private var viewModel = ServiceListViewModel()
    @Environment(\.openWindow) private var openWindow

    init() {
        // Request notification permission on launch
        NotificationService.shared.requestPermission()

        // BG-02: Respect user's Dock icon preference
        // LSUIElement = YES in Info.plist hides Dock icon by default.
        // If user has opted to show Dock icon, switch to .regular policy.
        if UserDefaults.standard.bool(forKey: "showDockIcon") {
            NSApp.setActivationPolicy(.regular)
        }

        // BG-04: One-time notification for first launch in background mode
        if !UserDefaults.standard.bool(forKey: "showDockIcon") {
            let hasShownBgNotice = UserDefaults.standard.bool(forKey: "hasShownBackgroundNotice")
            if !hasShownBgNotice {
                UserDefaults.standard.set(true, forKey: "hasShownBackgroundNotice")
                // Delay to let app fully launch before notification
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    NotificationService.shared.sendBackgroundModeNotice()
                }
            }
        }
    }

    /// Track whether dashboard was opened on launch
    @State private var hasOpenedDashboard = false

    var body: some Scene {
        // MARK: - MenuBar Popover (Primary Surface)
        MenuBarExtra("Dock Station", systemImage: "antenna.radiowaves.left.and.right") {
            MenuBarView(viewModel: viewModel)
                .onAppear {
                    // Auto-open Dashboard on first launch
                    if !hasOpenedDashboard {
                        hasOpenedDashboard = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            openWindow(id: "dashboard")
                        }
                    }
                }
        }
        .menuBarExtraStyle(.window)

        // MARK: - Dashboard Window (Secondary Surface)
        Window("Dock Station Dashboard", id: "dashboard") {
            DashboardView(viewModel: viewModel)
                .onAppear {
                    // Show Dock icon when Dashboard is open
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
        .defaultSize(width: 640, height: 480)

        // MARK: - Settings (⌘,)
        Settings {
            SettingsView()
        }
    }
}
