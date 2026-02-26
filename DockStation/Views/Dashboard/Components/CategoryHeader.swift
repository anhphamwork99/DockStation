import SwiftUI

/// Collapsible category section header (v1.1 Component Spec §2)
///
/// ALL CAPS label with count and rotating chevron.
/// Click toggles expand/collapse of child content.
struct CategoryHeader: View {
    let title: String
    let count: Int
    @Binding var isExpanded: Bool
    @Environment(\.colorScheme) var colorScheme

    @State private var isHovering = false

    var body: some View {
        VStack(spacing: 0) {
            Button(action: {
                withAnimation(DS.Motion.smooth) {
                    isExpanded.toggle()
                }
            }) {
                HStack {
                    // Category name (ALL CAPS)
                    Text(title.uppercased())
                        .font(.system(size: DS.Font.sm, weight: .medium))
                        .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))
                        .tracking(DS.Category.letterSpacing)

                    // Count
                    Text("(\(count))")
                        .font(.system(size: DS.Font.sm))
                        .foregroundColor(AdaptiveColor.textSecondary.resolve(for: colorScheme))

                    Spacer()

                    // Chevron
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .animation(DS.Motion.easeOut, value: isExpanded)
                }
                .frame(height: DS.Category.height)
                .padding(.horizontal, DS.Spacing.lg)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .fill(isHovering
                            ? AdaptiveColor.surfaceHover.resolve(for: colorScheme)
                            : .clear)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                withAnimation(DS.Motion.easeOut) {
                    isHovering = hovering
                }
                if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }

            // Thin divider
            Rectangle()
                .fill(AdaptiveColor.border.resolve(for: colorScheme))
                .frame(height: 1)
                .padding(.horizontal, DS.Spacing.lg)
        }
        .padding(.top, DS.Category.topMargin)
    }
}
