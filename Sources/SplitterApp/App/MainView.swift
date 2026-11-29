import SwiftUI

struct MainView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            List(Pane.allCases, selection: $model.pane) { pane in
                Label(pane.title, systemImage: pane.symbol).tag(pane)
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 220)
        } detail: {
            VStack(spacing: 0) {
                InstalledPartsBanner(model: model.installedParts)
                detail(of: model.pane ?? .profiles)
            }
            .navigationTitle((model.pane ?? .profiles).title)
        }
    }

    @ViewBuilder
    private func detail(of pane: Pane) -> some View {
        switch pane {
        case .profiles: ProfilesView(model: model.profiles, afterChange: model.refresh)
        case .links: LinksView(model: model.links)
        case .updates: UpdatesView(model: model.updates)
        case .advanced: AdvancedView(core: model.core, afterUninstall: model.showWelcomeAgain)
        }
    }
}
