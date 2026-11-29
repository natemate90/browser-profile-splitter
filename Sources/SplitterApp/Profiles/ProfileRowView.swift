import SwiftUI

struct ProfileRowView: View {
    let row: ProfileRow

    var body: some View {
        HStack(spacing: 10) {
            icon.frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                Text(row.detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if row.isRunning {
                Text("Running").font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var icon: some View {
        if let file = row.summary.icon, let picture = NSImage(contentsOf: file) {
            Image(nsImage: picture).resizable().interpolation(.high)
        } else {
            Image(systemName: "app.dashed").resizable().foregroundStyle(.secondary)
        }
    }
}
