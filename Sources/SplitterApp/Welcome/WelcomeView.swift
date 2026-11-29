import SwiftUI

struct WelcomeView: View {
    static let questions = [
        "A \"background item added\" notice, when you turn on the daily check for a new Brave.",
        "A question to confirm the default browser, when you let the link router open your links.",
        "A question whether Brave Link Router may control Brave Browser, at the first link. Allow it.",
    ]

    @ObservedObject var model: AppModel
    @ObservedObject var updates: UpdatesModel
    @ObservedObject private var activity: Activity
    @State private var isAdding = false

    init(model: AppModel, updates: UpdatesModel) {
        self.model = model
        self.updates = updates
        activity = updates.activity
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Welcome to \(AppName.text)").font(.title)
            Text("This app turns every Brave profile into an app of its own. Each has its own name, its own icon "
                + "and its own place in Command-Tab.")
            GroupBox("macOS asks you a few things on the way") {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(WelcomeView.questions, id: \.self) { Text("• \($0)") }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
            GroupBox("1. Fetch Brave") { fetch.frame(maxWidth: .infinity, alignment: .leading).padding(4) }
            GroupBox("2. Add your first profile") {
                HStack {
                    Text("Choose a name and a colour. The new profile opens when it is ready.")
                    Spacer()
                    Button("Add Profile…") { isAdding = true }.disabled(activity.isBusy)
                }
                .padding(4)
            }
            HStack {
                Spacer()
                Button("Skip") { model.showMainWindow() }
            }
        }
        .padding(28)
        .frame(maxWidth: 640)
        .sheet(isPresented: $isAdding) {
            NewProfileSheet(core: model.core) { added, usedKeptData in
                await model.profiles.noteAdded(added, usingKeptData: usedKeptData)
                await model.refresh()
                model.showMainWindow()
            }
        }
    }

    @ViewBuilder
    private var fetch: some View {
        VStack(alignment: .leading, spacing: 6) {
            if activity.isBusy {
                UpdateProgress(activity: activity)
            } else {
                HStack {
                    Text(updates.hasBrave
                        ? "\(updates.installedText) is fetched and checked."
                        : "Brave comes from Brave's servers and is checked before use. This takes a few minutes.")
                    Spacer()
                    Button(updates.hasBrave ? "Check for a Newer One" : "Fetch Brave") {
                        Task { await updates.updateNow() }
                    }
                }
            }
            if let problem = activity.problem {
                Text(problem).font(.callout).foregroundStyle(.red).textSelection(.enabled)
            }
        }
    }
}
