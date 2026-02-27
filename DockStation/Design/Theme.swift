import SwiftUI

// MARK: - Design Tokens
// Derived from UI-FOUNDATION.md
// Style: Warm Dock (Light) × Night Signal (Dark)

enum DS {
    // MARK: - Brand Colors (constant across modes)
    enum Brand {
        static let accent = Color("brand", bundle: nil)
        static let coral = Color(red: 1.0, green: 0.42, blue: 0.29) // #FF6B4A
    }

    // MARK: - Semantic Colors (adaptive light/dark)
    enum Colors {
        static let background = Color("ds-bg", bundle: nil)
        static let surface = Color("ds-surface", bundle: nil)
        static let surfaceHover = Color("ds-surface-hover", bundle: nil)
        static let border = Color("ds-border", bundle: nil)
        static let textPrimary = Color("ds-text-primary", bundle: nil)
        static let textSecondary = Color("ds-text-secondary", bundle: nil)
        static let textTertiary = Color("ds-text-tertiary", bundle: nil)
    }

    // MARK: - Hardcoded Fallbacks (if Asset Catalog not set up)
    enum Light {
        static let bg = Color(red: 0.99, green: 0.99, blue: 0.98)           // #FDFCFA
        static let surface = Color(red: 0.97, green: 0.96, blue: 0.95)      // #F7F5F2
        static let surfaceHover = Color(red: 0.95, green: 0.94, blue: 0.93) // #F2EFEC
        static let border = Color(red: 0.92, green: 0.91, blue: 0.89)       // #EBE8E4
        static let textPrimary = Color(red: 0.17, green: 0.16, blue: 0.15)  // #2C2825
        static let textSecondary = Color(red: 0.42, green: 0.40, blue: 0.38) // #6B6560 — 4.6:1 contrast
        static let textTertiary = Color(red: 0.54, green: 0.52, blue: 0.49)  // #8A847D — 3.5:1 contrast
    }

    enum Dark {
        static let bg = Color(red: 0.11, green: 0.11, blue: 0.12)           // #1C1C1E
        static let surface = Color(red: 0.17, green: 0.17, blue: 0.18)      // #2C2C2E
        static let surfaceHover = Color(red: 0.23, green: 0.23, blue: 0.24) // #3A3A3C
        static let border = Color(red: 0.22, green: 0.22, blue: 0.23)       // #38383A
        static let textPrimary = Color(red: 0.96, green: 0.96, blue: 0.97)  // #F5F5F7
        static let textSecondary = Color(red: 0.60, green: 0.60, blue: 0.62) // #98989D
        static let textTertiary = Color(red: 0.56, green: 0.56, blue: 0.58) // #8E8E93 — improved dark visibility
    }

    // MARK: - Spacing (8pt grid)
    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
    }

    // MARK: - Corner Radius
    enum Radius {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
    }

    // MARK: - Typography
    enum Font {
        static let xs: CGFloat = 11
        static let sm: CGFloat = 12
        static let base: CGFloat = 13
        static let lg: CGFloat = 15
    }

    // MARK: - Animation
    enum Motion {
        static let fast: Double = 0.15
        static let normal: Double = 0.25
        static let easeOut = Animation.easeOut(duration: fast)
        static let smooth = Animation.easeOut(duration: normal)
    }

    // MARK: - Popover Dimensions
    enum Layout {
        static let popoverWidth: CGFloat = 320
        static let popoverMaxHeight: CGFloat = 480
        static let dashboardMinWidth: CGFloat = 600
        static let dashboardMinHeight: CGFloat = 400
    }

    // MARK: - v1.1 Component Dimensions

    /// Tab bar tokens (Dashboard tab bar)
    enum Tab {
        static let height: CGFloat = 40              // 8pt grid: 5 × 8
        static let activeUnderlineHeight: CGFloat = 2 // Thin accent line
        static let gap: CGFloat = 24                  // DS.Spacing.xl
    }

    /// Category header tokens (collapsible groups)
    enum Category {
        static let height: CGFloat = 32              // 8pt grid: 4 × 8
        static let letterSpacing: CGFloat = 0.5      // ALL CAPS tracking
        static let topMargin: CGFloat = 16           // DS.Spacing.lg
        static let bottomMargin: CGFloat = 8         // DS.Spacing.sm
    }

    /// Inline rename field tokens
    enum Rename {
        static let fieldHeight: CGFloat = 28         // 4pt grid: 7 × 4
        static let fieldMinWidth: CGFloat = 120      // Minimum editable area
        static let buttonSize: CGFloat = 24          // 8pt grid: 3 × 8
        static let buttonRadius: CGFloat = 6         // Slightly smaller than sm(8)
    }

    /// Service card tokens
    enum Card {
        static let runningHeight: CGFloat = 56       // 8pt grid: 7 × 8
        static let stoppedOpacity: Double = 1.0      // No opacity penalty (de-emphasize via color only)
        static let gap: CGFloat = 4                  // DS.Spacing.xs between cards
    }

    // MARK: - v1.2 Status Colors
    enum Status {
        static let running = Color(red: 0.30, green: 0.75, blue: 0.40) // #4DBF66 — green
        static let stopped = Color(red: 0.60, green: 0.60, blue: 0.62) // #98989D — gray
    }

    // MARK: - v1.2 Service Icon Tokens (Phase 17)
    enum Icon {
        static let dashboardSize: CGFloat = 20   // Icon size in Dashboard cards
        static let menuBarSize: CGFloat = 16     // Icon size in MenuBar rows
        static let statusDotSize: CGFloat = 7    // Status dot overlay
    }
}

// MARK: - Adaptive Color Helper

/// Returns the correct color for current color scheme without Asset Catalog
struct AdaptiveColor {
    let light: Color
    let dark: Color

    func resolve(for scheme: ColorScheme) -> Color {
        scheme == .dark ? dark : light
    }
}

extension AdaptiveColor {
    static let background = AdaptiveColor(light: DS.Light.bg, dark: DS.Dark.bg)
    static let surface = AdaptiveColor(light: DS.Light.surface, dark: DS.Dark.surface)
    static let surfaceHover = AdaptiveColor(light: DS.Light.surfaceHover, dark: DS.Dark.surfaceHover)
    static let border = AdaptiveColor(light: DS.Light.border, dark: DS.Dark.border)
    static let textPrimary = AdaptiveColor(light: DS.Light.textPrimary, dark: DS.Dark.textPrimary)
    static let textSecondary = AdaptiveColor(light: DS.Light.textSecondary, dark: DS.Dark.textSecondary)
    static let textTertiary = AdaptiveColor(light: DS.Light.textTertiary, dark: DS.Dark.textTertiary)
}

// MARK: - Reusable Icon Button (macOS toolbar style)

/// Icon-only button with hover background. For use in toolbars/headers.
struct IconButton: View {
    let systemName: String
    var help: String = ""
    let action: () -> Void
    @Environment(\.colorScheme) var colorScheme
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            IconButtonLabel(systemName: systemName, isHovering: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { h in
            isHovering = h
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        .help(help)
    }
}

/// Shared icon label (used by IconButton and SettingsLink)
struct IconButtonLabel: View {
    let systemName: String
    var isHovering: Bool = false
    @Environment(\.colorScheme) var colorScheme
    @State private var internalHover = false

    private var hovering: Bool { isHovering || internalHover }

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(hovering
                ? AdaptiveColor.textPrimary.resolve(for: colorScheme)
                : AdaptiveColor.textSecondary.resolve(for: colorScheme))
            .frame(width: 30, height: 30)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.sm)
                    .fill(hovering
                        ? AdaptiveColor.surfaceHover.resolve(for: colorScheme)
                        : .clear)
            )
            .contentShape(Rectangle())
            .onHover { internalHover = $0 }
    }
}

/// Refresh button with scanning animation + completion feedback
struct RefreshButton: View {
    let isScanning: Bool
    let action: () -> Void
    @Environment(\.colorScheme) var colorScheme

    @State private var isHovering = false
    @State private var showCheck = false
    @State private var wasScanning = false

    var body: some View {
        Button(action: action) {
            ZStack {
                // Spinning arrow (visible when NOT showing check)
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(isScanning
                        ? DS.Brand.coral
                        : (isHovering
                            ? AdaptiveColor.textPrimary.resolve(for: colorScheme)
                            : AdaptiveColor.textSecondary.resolve(for: colorScheme)))
                    .rotationEffect(.degrees(isScanning ? 360 : 0))
                    .animation(
                        isScanning
                            ? .linear(duration: 0.8).repeatForever(autoreverses: false)
                            : .default,
                        value: isScanning
                    )
                    .opacity(showCheck ? 0 : 1)

                // Checkmark flash (brief success indicator)
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.green)
                    .opacity(showCheck ? 1 : 0)
                    .scaleEffect(showCheck ? 1 : 0.5)
            }
            .frame(width: 30, height: 30)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.sm)
                    .fill(isHovering
                        ? AdaptiveColor.surfaceHover.resolve(for: colorScheme)
                        : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in
            isHovering = h
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        .help("Refresh now")
        .onChange(of: isScanning) { _, newValue in
            if !newValue && wasScanning {
                // Scan just completed → flash checkmark
                withAnimation(.easeOut(duration: 0.2)) { showCheck = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    withAnimation(.easeIn(duration: 0.2)) { showCheck = false }
                }
            }
            wasScanning = newValue
        }
    }
}

/// Copy JSON button with checkmark feedback (v1.2 EXPORT-01, EXPORT-04)
struct CopyJSONButton: View {
    let action: () -> Void
    @Environment(\.colorScheme) var colorScheme
    @State private var isHovering = false
    @State private var showCheck = false

    var body: some View {
        Button(action: {
            action()
            // Flash checkmark feedback (EXPORT-04)
            withAnimation(.easeOut(duration: 0.2)) { showCheck = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                withAnimation(.easeIn(duration: 0.2)) { showCheck = false }
            }
        }) {
            ZStack {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(isHovering
                        ? AdaptiveColor.textPrimary.resolve(for: colorScheme)
                        : AdaptiveColor.textSecondary.resolve(for: colorScheme))
                    .opacity(showCheck ? 0 : 1)

                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.green)
                    .opacity(showCheck ? 1 : 0)
                    .scaleEffect(showCheck ? 1 : 0.5)
            }
            .frame(width: 30, height: 30)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.sm)
                    .fill(isHovering
                        ? AdaptiveColor.surfaceHover.resolve(for: colorScheme)
                        : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in
            isHovering = h
            if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
        }
        .help("Copy all services as JSON")
    }
}

/// Shared ⋯ menu label with hover state (used by ServiceRowView + RunningServiceCard)
struct MoreMenuLabel: View {
    @Environment(\.colorScheme) var colorScheme
    @State private var isHovering = false

    var body: some View {
        Image(systemName: "ellipsis")
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(isHovering
                ? AdaptiveColor.textPrimary.resolve(for: colorScheme)
                : AdaptiveColor.textTertiary.resolve(for: colorScheme))
            .frame(width: 24, height: 24)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.sm)
                    .fill(isHovering
                        ? AdaptiveColor.surfaceHover.resolve(for: colorScheme)
                        : .clear)
            )
            .contentShape(Rectangle())
            .onHover { h in
                isHovering = h
                if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
    }
}
