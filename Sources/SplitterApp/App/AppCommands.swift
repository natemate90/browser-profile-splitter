import SwiftUI

struct AppCommands: Commands {
    @ObservedObject var model: AppModel
    @ObservedObject private var profiles: ProfilesModel
    @ObservedObject private var longWork: LongWork
    @ObservedObject private var appRelease: AppReleaseModel

    init(model: AppModel) {
        self.model = model
        profiles = model.profiles
        longWork = model.longWork
        appRelease = model.appRelease
    }

    private var selected: ProfileItem? {
        model.showsMainWindow && model.pane == .profiles ? profiles.selected : nil
    }

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About \(AppName.text)", action: AboutPanel.show)
            Button("Check for Updates…", action: appRelease.checkNow)
                .disabled(!appRelease.canCheck)
        }
        CommandGroup(replacing: .newItem) {
            Button("New Profile…") {
                Task { await model.startAddingProfile() }
            }
            .keyboardShortcut("n")
        }
        SidebarCommands()
        CommandMenu("Profile") {
            Button("Open") {
                if let selected { Task { await profiles.open(selected) } }
            }
            .keyboardShortcut("o")
            .disabled(selected?.canOpen != true || longWork.isRunning)
            Button("Change Icon…") {
                if let selected { profiles.startChangingIcon(of: selected) }
            }
            .keyboardShortcut("i")
            .disabled(selected?.canChangeIcon != true)
            Button("Update") {
                if let selected { Task { await profiles.update(selected) } }
            }
            .disabled(selected?.canUpdate != true || longWork.isRunning)
            Button("Quit and Reopen") {
                if let selected { Task { await profiles.restart(selected) } }
            }
            .disabled(selected?.needsRestart != true || longWork.isRunning)
            Button("Repair") {
                if let selected { Task { await profiles.repair(selected) } }
            }
            .disabled(selected?.canRepair != true || longWork.isRunning)
            Divider()
            Button("Remove…") {
                if let selected { profiles.startRemoving(selected) }
            }
            .keyboardShortcut(.delete)
            .disabled(selected == nil)
        }
        CommandGroup(after: .toolbar) {
            Button("Refresh") {
                Task { await model.refresh() }
            }
            .keyboardShortcut("r")
        }
        CommandGroup(replacing: .help) {
            if let manual = AppName.manual {
                Link("\(AppName.text) Manual", destination: manual)
            }
        }
    }
}
