import SwiftUI

struct WelcomeView: View {
    static let questions = [
        "A \"background item added\" notice for psplit, when the daily check for a new Brave is turned on.",
        "A question to confirm the default browser, when you let the link router open your links.",
        "A question whether Brave Link Router may control Brave Browser, at the first link. Allow it.",
    ]

    @ObservedObject var model: AppModel
    @ObservedObject var updates: UpdatesModel
    @ObservedObject var profiles: ProfilesModel
    @ObservedObject var longWork: LongWork
    @ObservedObject private var activity: Activity
    @ObservedObject private var dailyCheck: Activity

    init(model: AppModel) {
        self.model = model
        updates = model.updates
        profiles = model.profiles
        longWork = model.longWork
        activity = model.updates.activity
        dailyCheck = model.updates.dailyCheck
    }

    var body: some View {
        ScrollView {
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
                GroupBox("1. Fetch Brave") { step { fetch } }
                GroupBox("2. Keep Brave up to date") { step { dailyCheckChoice } }
                GroupBox("3. Add your first profile") { step { firstProfile } }
                HStack {
                    Spacer()
                    Button("Skip", action: model.showMainWindow)
                }
            }
            .padding(28)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $profiles.newProfile) { newProfile in
            NewProfileSheetView(model: newProfile, longWork: longWork, onAdded: model.profileWasAdded)
        }
    }

    private func step(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
    }

    @ViewBuilder
    private var fetch: some View {
        if activity.isBusy {
            UpdateProgressView(activity: activity)
        } else {
            Text(updates.hasBrave
                ? "\(updates.fetchedText) is fetched and checked."
                : "Brave comes from Brave's servers and is checked before use. This takes a few minutes.")
            if !updates.hasBrave, let outcome = updates.outcome {
                Text(outcome).font(.callout).foregroundStyle(.secondary)
            }
            trailing {
                Button(updates.hasBrave ? "Check for a Newer One" : "Fetch Brave") {
                    Task { await updates.updateNow() }
                }
                .disabled(longWork.isRunning)
            }
        }
        if let problem = activity.problem {
            Text(problem).font(.callout).foregroundStyle(.red).textSelection(.enabled)
        }
    }

    @ViewBuilder
    private var dailyCheckChoice: some View {
        if updates.dailyCheckIsOn {
            Text("The daily check for a new Brave is on.")
        } else {
            Toggle("Check for a new Brave every day", isOn: $model.welcomeTurnsDailyCheckOn)
            Text("It is turned on when you add the profile. macOS then shows a \"background item added\" notice "
                + "for psplit. Without the check, Brave gets no updates.")
                .font(.callout).foregroundStyle(.secondary)
        }
        if let problem = dailyCheck.problem {
            Text(problem).font(.callout).foregroundStyle(.red).textSelection(.enabled)
        }
    }

    @ViewBuilder
    private var firstProfile: some View {
        Text("Choose a name and a colour. The new profile opens when it is ready.")
        trailing {
            Button("New Profile…") {
                Task { await model.startAddingProfile() }
            }
            .disabled(longWork.isRunning)
        }
    }

    private func trailing(@ViewBuilder _ content: () -> some View) -> some View {
        HStack {
            Spacer()
            content()
        }
    }
}
