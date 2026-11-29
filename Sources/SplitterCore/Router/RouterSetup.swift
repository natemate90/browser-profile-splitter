import Foundation

public struct RouterState: Equatable {
    public let app: URL
    public let isInstalled: Bool
    public let isRunning: Bool
    public let defaultBrowser: DefaultBrowserState
}

public struct RouterTurnedOn: Equatable {
    public let app: URL
    public let settingsFolder: URL
    public let lastClick: URL
    public let isRegistered: Bool
}

public struct RouterTurnedOff: Equatable {
    public let app: URL
    public let appWasFound: Bool
    public let keptSettingsFolder: URL?
}

public struct RouterSetup {
    let tools: SystemTools

    public init() {
        tools = .onThisMac
    }

    init(tools: SystemTools) {
        self.tools = tools
    }

    public var settings: RouterSettings { RouterSettings(folder: locations.router) }

    public func state() throws -> RouterState {
        try tools.ordinaryUser.require()
        let app = locations.routerApp
        return RouterState(app: app, isInstalled: RouterApp.isRouter(app), isRunning: tools.routerProcesses.isRunning(app),
                           defaultBrowser: tools.defaultBrowser.state)
    }

    public func turnOn(installing program: URL) throws -> RouterTurnedOn {
        try requireOrdinaryUserAndOwnFolders()
        return try tools.deedLog.logged("Installing the link router") {
            try RouterInstall(locations: locations, tools: tools.tools, verifier: tools.verifier,
                              processes: tools.routerProcesses, pause: tools.pause).install(program)
        }
    }

    public func turnOff(userSaysAnotherBrowserIsTheDefault: Bool) throws -> RouterTurnedOff {
        try requireOrdinaryUserAndOwnFolders()
        return try tools.deedLog.logged("Removing the link router") {
            if Files.existsEvenAsLink(locations.routerApp) {
                try requireAnotherDefaultBrowser(confirmedByUser: userSaysAnotherBrowserIsTheDefault)
            }
            let wasFound = try removal.removeApp()
            let settings = Files.existsEvenAsLink(locations.router) ? locations.router : nil
            return RouterTurnedOff(app: locations.routerApp, appWasFound: wasFound, keptSettingsFolder: settings)
        }
    }

    private var locations: Locations { tools.locations }

    private var removal: RouterRemoval {
        RouterRemoval(locations: locations, tools: tools.tools, processes: tools.routerProcesses, pause: tools.pause)
    }

    private func requireOrdinaryUserAndOwnFolders() throws {
        try tools.ordinaryUser.require()
        try OwnFolders(locations: locations).require()
    }

    private func requireAnotherDefaultBrowser(confirmedByUser isConfirmed: Bool) throws {
        switch tools.defaultBrowser.state {
        case .router:
            throw Problem("Brave Link Router is still the default browser. Open System Settings, then Desktop & Dock. "
                + "Set \"Default web browser\" to another browser. Nothing was changed.")
        case .unknown where !isConfirmed:
            throw Problem("the default browser could not be read and was not confirmed. Nothing was changed.")
        case .unknown, .anotherBrowser:
            return
        }
    }
}
