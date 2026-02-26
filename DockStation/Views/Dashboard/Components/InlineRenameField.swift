import SwiftUI

/// Inline rename text field for service names (v1.1 Component Spec §4)
///
/// Shows a text field with save/cancel buttons.
/// Enter → save, Esc → cancel, empty save → clear custom name.
struct InlineRenameField: View {
    let currentName: String
    let onSave: (String) -> Void
    let onCancel: () -> Void
    @Environment(\.colorScheme) var colorScheme

    @State private var editText: String = ""
    @FocusState private var isFocused: Bool
    @State private var saveHovering = false
    @State private var cancelHovering = false

    var body: some View {
        HStack(spacing: DS.Spacing.xs) {
            // Text field
            TextField("Service name", text: $editText)
                .textFieldStyle(.plain)
                .font(.system(size: DS.Font.base))
                .foregroundColor(AdaptiveColor.textPrimary.resolve(for: colorScheme))
                .frame(height: DS.Rename.fieldHeight)
                .frame(minWidth: DS.Rename.fieldMinWidth)
                .padding(.horizontal, DS.Spacing.xs)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .fill(AdaptiveColor.surface.resolve(for: colorScheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .stroke(DS.Brand.coral, lineWidth: 1)
                )
                .focused($isFocused)
                .onSubmit { onSave(editText.trimmingCharacters(in: .whitespaces)) }
                .onExitCommand { onCancel() }

            // ✓ Save button
            Button(action: { onSave(editText.trimmingCharacters(in: .whitespaces)) }) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(DS.Brand.coral)
                    .frame(width: DS.Rename.buttonSize, height: DS.Rename.buttonSize)
                    .background(
                        RoundedRectangle(cornerRadius: DS.Rename.buttonRadius)
                            .fill(saveHovering
                                ? DS.Brand.coral.opacity(0.15)
                                : .clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { saveHovering = $0 }
            .help("Save name")

            // ✕ Cancel button
            Button(action: { onCancel() }) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(AdaptiveColor.textTertiary.resolve(for: colorScheme))
                    .frame(width: DS.Rename.buttonSize, height: DS.Rename.buttonSize)
                    .background(
                        RoundedRectangle(cornerRadius: DS.Rename.buttonRadius)
                            .fill(cancelHovering
                                ? AdaptiveColor.surfaceHover.resolve(for: colorScheme)
                                : .clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { cancelHovering = $0 }
            .help("Cancel rename")
        }
        .onAppear {
            editText = currentName
            // Focus after brief delay to ensure view is rendered
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isFocused = true
            }
        }
    }
}
