import SwiftUI

struct UpdatesView: View {
    @ObservedObject var model: UpdatesModel
    @ObservedObject private var activity: Activity
    @ObservedObject private var dailyCheck: Activity

    init(model: UpdatesModel) {
        self.model = model
        activity = model.activity
        dailyCheck = model.dailyCheck
    }

    var body: some View {
        VStack(spacing: 0) {
            Messages(activity: activity, notice: $model.notice)
            Messages(activity: dailyCheck)
            Form {
                Section {
                    LabeledContent("Fetched", value: model.installedText)
                    LabeledContent("Latest known", value: model.latestText)
                    LabeledContent("Last check", value: model.lastCheckText)
                    if activity.isBusy {
                        UpdateProgress(activity: activity)
                    } else {
                        LabeledContent(model.outcome ?? "") {
                            Button("Check Now") { Task { await model.checkNow() } }
                            Button("Update Now") { Task { await model.updateNow() } }
                        }
                    }
                } header: {
                    Text("Brave")
                } footer: {
                    Text("Brave is fetched from Brave's servers and checked before use. Each profile takes a new version "
                        + "at its next start.")
                }
                Section {
                    Toggle("Check for a new Brave every day", isOn: dailyCheckIsOn).disabled(dailyCheck.isBusy)
                    if let problem = model.dailyCheckProblem {
                        Text(problem).font(.callout).foregroundStyle(.red)
                    }
                } footer: {
                    Text("The check runs in the background at 11:17 each day and at login. macOS shows a "
                        + "\"background item added\" notice when you turn it on.")
                }
            }
            .formStyle(.grouped)
        }
    }

    private var dailyCheckIsOn: Binding<Bool> {
        Binding(get: { model.dailyCheckIsOn }, set: { wanted in Task { await model.setDailyCheck(wanted) } })
    }
}
