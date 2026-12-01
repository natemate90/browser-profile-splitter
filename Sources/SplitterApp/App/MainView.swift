import SwiftUI

struct MainView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var longWork: LongWork

    var body: some View {
        NavigationSplitView {
            List(Pane.allCases, selection: $model.pane) { pane in
                Label(pane.title, systemImage: pane.symbol).tag(pane)
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 220)
        } detail: {
            VStack(spacing: 0) {
                AppReleaseBarView(model: model.appRelease)
                InstalledPartsBarView(model: model.installedParts, longWork: longWork)
                detail(of: model.pane ?? .profiles)
                if let running = longWork.running { runningBar(running) }
            }
            .navigationTitle((model.pane ?? .profiles).title)
        }
        .task { await model.appRelease.check() }
    }

    @ViewBuilder
    private func detail(of pane: Pane) -> some View {
        switch pane {
        case .profiles:
            ProfilesView(model: model.profiles, longWork: longWork, onAdded: model.profileWasAdded,
                         afterChange: model.refresh)
        case .links:
            LinksView(model: model.links, profiles: model.profiles, longWork: longWork)
        case .updates:
            UpdatesView(model: model.updates, longWork: longWork, appRelease: model.appRelease)
        case .advanced:
            AdvancedView(services: model.services, longWork: longWork, afterUninstall: model.showWelcomeAgain)
        }
    }

    private func runningBar(_ running: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("\(running)… Other changes wait until it has finished.").font(.callout).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.5))
    }
}
