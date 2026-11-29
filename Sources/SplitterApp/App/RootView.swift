import SwiftUI

struct RootView: View {
    @ObservedObject var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch model.screen {
            case .loading: ProgressView()
            case .welcome: WelcomeView(model: model)
            case .main: MainView(model: model, longWork: model.longWork)
            }
        }
        .task { await model.start() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, model.screen != .loading else { return }
            Task { await model.refresh() }
        }
    }
}
