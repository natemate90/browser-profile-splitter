import SwiftUI

struct ProfileRowView: View {
    let item: ProfileItem
    let icon: NSImage?

    var body: some View {
        HStack(spacing: 10) {
            picture.frame(width: 36, height: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                Text(item.detail).font(.callout).foregroundStyle(.secondary).help(item.fullVersion ?? "")
            }
            Spacer()
            if item.isRunning {
                Text("Running").font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var picture: some View {
        if let icon {
            Image(nsImage: icon).resizable().interpolation(.high)
        } else {
            Image(systemName: "app.dashed").resizable().foregroundStyle(.secondary)
        }
    }
}
