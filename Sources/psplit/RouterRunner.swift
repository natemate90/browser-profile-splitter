import SplitterCore

struct RouterRunner {
    let router: RouterSetup
    let programs: ShippedPrograms
    let console: Console

    func run(_ command: RouterCommand) throws {
        switch command {
        case .on: try turnOn()
        case .off: try turnOff()
        case .status: try showState()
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
        let hasWord = needsWord && RemovalRunner(console: console).hearsThatAnotherBrowserIsTheDefault()
        let done = try router.turnOff(userSaysAnotherBrowserIsTheDefault: hasWord)
        console.line(done.appWasFound ? "Removed \(done.app.path)" : "No router app found at \(done.app.path)")
        if let settings = done.keptSettingsFolder {
            console.line("Kept the settings and the click log: \(settings.path)")
        }
        console.line("Done.")
    }

    private func showState() throws {
        let state = try router.state(comparedWith: programs.linkRouter)
        console.line("Router app: \(state.isInstalled ? state.app.path : "not installed")")
        guard state.isInstalled else { return }
        console.line("Running: \(state.isRunning ? "yes" : "no")")
        console.line("Default browser: \(text(of: state.defaultBrowser))")
        if state.differsFromShipped {
            console.line("The installed router differs from this psplit. Run: psplit router on")
        }
    }

    private func text(of browser: DefaultBrowserState) -> String {
        switch browser {
        case .router: return "Brave Link Router"
        case .anotherBrowser: return "another browser"
        case .unknown: return "could not be read"
        }
    }
}
