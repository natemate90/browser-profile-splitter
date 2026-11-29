import SwiftUI

struct InstalledPartsBanner: View {
    @ObservedObject var model: InstalledPartsModel
    @ObservedObject private var activity: Activity

    init(model: InstalledPartsModel) {
        self.model = model
        activity = model.activity
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Messages(activity: activity)
            if model.needsUpdate {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.app")
                    Text("\(model.differing.all.count) installed part(s) differ from the ones in this app.")
                        .help(model.differing.all.map(PlainText.path).joined(separator: "\n"))
                    Spacer()
                    if activity.isBusy { ProgressView().controlSize(.small) }
                    Button("Update Installed Parts") {
                        Task { await model.update() }
                    }
                    .disabled(activity.isBusy)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.quaternary.opacity(0.5))
            }
        }
    }
}
