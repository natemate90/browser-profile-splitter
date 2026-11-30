import SplitterCore
import SwiftUI

struct AppReleaseBarView: View {
    @ObservedObject var model: AppReleaseModel

    var body: some View {
        if let version = model.newerVersion, let page = URL(string: AppRelease.downloadPage) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").accessibilityHidden(true)
                Text("Version \(version) of this app is available.")
                Spacer()
                Link("Download", destination: page).help("Opens \(AppRelease.downloadPage) in your browser.")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.quaternary.opacity(0.5))
        }
    }
}
