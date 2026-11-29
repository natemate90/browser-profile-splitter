import SplitterCore

struct RouterRunner {
    let router: RouterSetup
    let programs: BuiltPrograms
    let console: Console

    func run(_ command: RouterCommand) throws {
        switch command {
        case .on: try turnOn()
        case .off: try turnOff()
        }
    }

    private func turnOn() throws {
        let done = try router.turnOn(installing: programs.linkRouter)
        if !done.isRegistered {
            console.line("Could not register the app. Open it once from Finder instead.")
        }
        console.line("Done. The router is at: \(done.app.path)")
        console.line("")
        console.line("Next steps, by hand:")
        console.line("1. Quit System Settings if it is open, then open it again.")
        console.line("2. Go to Desktop & Dock, then \"Default web browser\".")
        console.line("3. Choose \"Brave Link Router\" and confirm the dialog.")
        console.line("4. Click a link in another app, for example Mail.")
        console.line("5. macOS may ask once if the router may control Brave Browser. Allow it.")
        console.line("6. Read the result of the click here:")
        console.line("   \(done.lastClick.path)")
    }

    private func turnOff() throws {
        let state = try router.state()
        let needsWord = state.isInstalled && state.defaultBrowser == .unknown
        let hasWord = needsWord && RemovalTalk(console: console).hearsThatAnotherBrowserIsTheDefault()
        let done = try router.turnOff(userSaysAnotherBrowserIsTheDefault: hasWord)
        console.line(done.appWasFound ? "Removed \(done.app.path)" : "No router app found at \(done.app.path)")
        if let settings = done.keptSettingsFolder {
            console.line("Kept the settings and the click log: \(settings.path)")
        }
        console.line("Done.")
    }
}
