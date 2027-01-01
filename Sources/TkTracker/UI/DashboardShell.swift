import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SidebarDestination: View {
    let title: String
    let icon: String
    let selected: Bool
    var working = 0
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .foregroundStyle(selected ? Theme.accent : Color.primary.opacity(0.8))
                    .frame(width: 17)
                Text(title).fontWeight(selected ? .semibold : .regular)
                Spacer(minLength: 0)
                if working > 0 {
                    Circle().fill(Theme.positiveText).frame(width: 7, height: 7)
                    Text(working.formatted()).font(.callout.monospacedDigit())
                }
            }
            .padding(.horizontal, 10).frame(height: 34)
            .background(selected ? Theme.selection : hovered ? Theme.track : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(working > 0 ? "\(title), \(working) working now" : title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
