import SwiftUI

struct InstalledPartsBarView: View {
    @ObservedObject var model: InstalledPartsModel
    @ObservedObject var longWork: LongWork
    @ObservedObject private var activity: Activity

    init(model: InstalledPartsModel, longWork: LongWork) {
        self.model = model
        self.longWork = longWork
        activity = model.activity
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ActivityMessagesView(activity: activity)
            if model.needsUpdate {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.app").accessibilityHidden(true)
                    Text(model.sentence).help(model.differing.map(PlainText.path).joined(separator: "\n"))
                    Spacer()
                    if activity.isBusy { ProgressView().controlSize(.small) }
                    Button("Update Installed Parts") {
                        Task { await model.update() }
                    }
                    .disabled(longWork.isRunning)
                    .help(longWork.reasonToWait ?? "Replaces them with the copies in this app.")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.quaternary.opacity(0.5))
            }
        }
    }
}
