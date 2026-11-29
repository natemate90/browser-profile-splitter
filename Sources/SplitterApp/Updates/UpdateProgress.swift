import SwiftUI

struct UpdateProgress: View {
    @ObservedObject var activity: Activity

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                bar
                Button("Cancel") { activity.cancel() }
            }
            Text(activity.step ?? "Starting…").font(.callout).foregroundStyle(.secondary).lineLimit(2)
        }
    }

    @ViewBuilder
    private var bar: some View {
        if let fraction = activity.fractionDownloaded {
            ProgressView(value: fraction) {
                Text("Downloading Brave: \(Int(fraction * 100)) %")
            }
        } else {
            ProgressView().progressViewStyle(.linear)
        }
    }
}
