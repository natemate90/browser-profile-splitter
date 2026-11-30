import SwiftUI

struct UpdatesView: View {
    static let timeBetweenLooks = Duration.seconds(3)

    @ObservedObject var model: UpdatesModel
    @ObservedObject var longWork: LongWork
    let appRelease: AppReleaseModel
    @ObservedObject private var activity: Activity
    @ObservedObject private var dailyCheck: Activity

    init(model: UpdatesModel, longWork: LongWork, appRelease: AppReleaseModel) {
        self.model = model
        self.longWork = longWork
        self.appRelease = appRelease
        activity = model.activity
        dailyCheck = model.dailyCheck
    }

    var body: some View {
        VStack(spacing: 0) {
            ActivityMessagesView(activity: activity, notice: $model.notice)
            ActivityMessagesView(activity: dailyCheck)
            Form {
                Section {
                    LabeledContent("Fetched", value: model.fetchedText).help(model.fetchedDetail)
                    LabeledContent("Latest known", value: model.latestText)
                    LabeledContent("Last check", value: model.lastCheckText)
                    if activity.isBusy {
                        UpdateProgressView(activity: activity)
                    } else {
                        if let outcome = model.outcome { Text(outcome) }
                        HStack {
                            Spacer()
                            Button("Check Now") { Task { await model.checkNow() } }
                            Button("Update Now") { Task { await model.updateNow() } }
                        }
                        .disabled(longWork.isRunning)
                        .help(longWork.reasonToWait ?? "")
                    }
                } header: {
                    Text("Brave")
                } footer: {
                    Text("Brave is fetched from Brave's servers and checked before use. Each profile takes a new version "
                        + "at its next start.")
                }
                Section {
                    Toggle("Check for a new Brave every day", isOn: dailyCheckIsOn)
                        .disabled(longWork.isRunning)
                        .help(longWork.reasonToWait ?? "")
                    if let problem = model.dailyCheckProblem {
                        Text(problem).font(.callout).foregroundStyle(.red)
                    }
                } footer: {
                    Text("The check runs in the background \(UpdatesModel.schedule). macOS shows a "
                        + "\"background item added\" notice when you turn it on.")
                }
                AppReleaseSectionView(model: appRelease)
            }
            .formStyle(.grouped)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: UpdatesView.timeBetweenLooks)
                await model.refresh()
            }
        }
    }

    private var dailyCheckIsOn: Binding<Bool> {
        Binding(get: { model.dailyCheckIsOn }, set: { wanted in Task { await model.setDailyCheck(wanted) } })
    }
}
