import SwiftUI

/// Settings panel — accessible via ⌘, or "Settings..." in MenuBar
///
/// Sections:
/// 1. Port Range Filter — configure which ports to show
/// 2. Scan Interval — how often to check for changes
/// 3. Notifications — toggle notification delivery
/// 4. Appearance — theme mode + Dock icon visibility
/// 5. About — app info
struct SettingsView: View {
    @AppStorage("portFilterEnabled") private var portFilterEnabled = false
    @AppStorage("portMin") private var portMin = 3000
    @AppStorage("portMax") private var portMax = 9999
    @AppStorage("scanInterval") private var scanInterval: Double = 3.0
    @AppStorage("notificationsEnabled") private var notificationsEnabled = true
    @AppStorage("showDockIcon") private var showDockIcon = false
    @AppStorage("appearanceMode") private var appearanceMode: AppearanceMode = .system

    var body: some View {
        Form {
            // MARK: - Port Range Filter
            GroupBox(label: Label("Port Range", systemImage: "number")) {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    Toggle("Filter by port range", isOn: $portFilterEnabled)

                    if portFilterEnabled {
                        HStack(spacing: DS.Spacing.md) {
                            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                Text("Min Port")
                                    .font(.system(size: DS.Font.xs))
                                    .foregroundColor(.secondary)
                                TextField("3000", value: $portMin, format: .number)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 80)
                            }

                            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                Text("Max Port")
                                    .font(.system(size: DS.Font.xs))
                                    .foregroundColor(.secondary)
                                TextField("9999", value: $portMax, format: .number)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 80)
                            }
                        }

                        // Preset buttons
                        HStack(spacing: DS.Spacing.sm) {
                            presetButton("Dev Ports", min: 3000, max: 9999)
                            presetButton("All Ports", min: 1, max: 65535)
                            presetButton("High Ports", min: 1024, max: 65535)
                        }
                    }
                }
                .padding(DS.Spacing.sm)
            }

            // MARK: - Scan Interval
            GroupBox(label: Label("Scan Interval", systemImage: "timer")) {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    Picker("Check for changes every", selection: $scanInterval) {
                        Text("1 second").tag(1.0)
                        Text("3 seconds").tag(3.0)
                        Text("5 seconds").tag(5.0)
                        Text("10 seconds").tag(10.0)
                        Divider()
                        Text("30 seconds").tag(30.0)
                        Text("1 minute").tag(60.0)
                        Text("2 minutes").tag(120.0)
                        Text("5 minutes").tag(300.0)
                        Text("10 minutes").tag(600.0)
                    }

                    Text("Lower intervals use more CPU. 3 seconds is recommended for active development.")
                        .font(.system(size: DS.Font.xs))
                        .foregroundColor(.secondary)
                }
                .padding(DS.Spacing.sm)
            }

            // MARK: - Notifications
            GroupBox(label: Label("Notifications", systemImage: "bell")) {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Toggle("Enable notifications", isOn: $notificationsEnabled)

                    Text("Get notified when services start, stop, or conflict.")
                        .font(.system(size: DS.Font.xs))
                        .foregroundColor(.secondary)
                }
                .padding(DS.Spacing.sm)
            }

            // MARK: - Appearance
            GroupBox(label: Label("Appearance", systemImage: "paintbrush")) {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    // Theme mode picker
                    Picker("Theme", selection: $appearanceMode) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: appearanceMode) { _, newValue in
                        newValue.apply()
                    }

                    Divider()

                    // Dock icon toggle
                    Toggle("Show Dock Icon", isOn: $showDockIcon)
                        .onChange(of: showDockIcon) { _, newValue in
                            if newValue {
                                NSApp.setActivationPolicy(.regular)
                                NSApp.activate(ignoringOtherApps: true)
                            } else {
                                // Close windows before switching to .accessory
                                NSApp.windows
                                    .filter { $0.title != "Item-0" } // Keep MenuBarExtra
                                    .forEach { $0.close() }
                                NSApp.setActivationPolicy(.accessory)
                            }
                        }

                    Text("When off, DockStation runs as a menu bar utility only.")
                        .font(.system(size: DS.Font.xs))
                        .foregroundColor(.secondary)
                }
                .padding(DS.Spacing.sm)
            }

            // MARK: - About
            GroupBox(label: Label("About", systemImage: "info.circle")) {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    HStack {
                        Text("Dock Station")
                            .font(.system(size: DS.Font.base, weight: .semibold))
                        Spacer()
                        Text("v1.2")
                            .font(.system(size: DS.Font.sm))
                            .foregroundColor(.secondary)
                    }

                    Text("Monitor and control your local dev services from the menu bar.")
                        .font(.system(size: DS.Font.xs))
                        .foregroundColor(.secondary)
                }
                .padding(DS.Spacing.sm)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 560)
        .onAppear {
            // Apply saved appearance on settings open
            appearanceMode.apply()
        }
    }

    // MARK: - Helpers

    private func presetButton(_ title: String, min: Int, max: Int) -> some View {
        Button(title) {
            portMin = min
            portMax = max
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .tint(portMin == min && portMax == max ? DS.Brand.coral : nil)
    }
}

// MARK: - Appearance Mode

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    func apply() {
        switch self {
        case .system:
            NSApp.appearance = nil // Follow system
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

