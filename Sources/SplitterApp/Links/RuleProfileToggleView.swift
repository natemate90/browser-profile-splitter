import SwiftUI

struct RuleProfileToggleView: View {
    let choice: RuleProfileChoice
    let icon: NSImage?
    let toggle: () -> Void
    @Environment(\.isEnabled) private var isListEnabled

    var body: some View {
        Toggle(isOn: isSelected) {
            picture.padding(3).contentShape(Rectangle())
        }
        .toggleStyle(.button)
        .buttonStyle(RulePictureButtonStyle())
        .accessibilityLabel(choice.spokenName)
        .accessibilityHint(choice.hint)
        .disabled(!choice.canChange)
        .overlay { selectionMark.allowsHitTesting(false).accessibilityHidden(true) }
        .opacity(isListEnabled ? 1 : 0.5)
        .help(choice.help)
    }

    private var isSelected: Binding<Bool> {
        Binding(get: { choice.isSelected }, set: { _ in toggle() })
    }

    @ViewBuilder
    private var picture: some View {
        if !choice.isInstalled {
            Text(choice.title).frame(height: RuleLayout.iconSize).padding(.horizontal, 6)
        } else if let icon {
            Image(nsImage: icon).resizable().interpolation(.high)
                .frame(width: RuleLayout.iconSize, height: RuleLayout.iconSize)
        } else {
            Text(choice.initials).bold()
                .frame(width: RuleLayout.iconSize, height: RuleLayout.iconSize)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        }
    }

    @ViewBuilder
    private var selectionMark: some View {
        if let symbol = choice.selectedSymbol {
            RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: 2)
            Image(systemName: symbol)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, Color.accentColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .offset(x: 4, y: 4)
        }
    }
}
