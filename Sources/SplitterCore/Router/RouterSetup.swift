import Foundation

public struct RouterState: Equatable {
    public let app: URL
    public let isInstalled: Bool
    public let isRunning: Bool
    public let defaultBrowser: DefaultBrowserState
    public let differsFromShipped: Bool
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
    let mac: Mac
    let output: Output

    public init(messages: @escaping MessageSink = { _ in }) {
        self.init(mac: .real, output: Output(sendingTo: messages))
    }

    init(mac: Mac, output: Output = .silent) {
        self.mac = mac
        self.output = output
    }

    public var places: RouterPlaces { RouterPlaces(locations: locations) }
    public var settings: RouterSettings { RouterSettings(folder: locations.router) }

    public func state(comparedWith shippedLinkRouter: URL? = nil) throws -> RouterState {
        try mac.ordinaryUser.require()
        let app = locations.routerApp
        let isInstalled = RouterApp.isRouter(app)
        let isCurrent = shippedLinkRouter.map { RouterApp.isBuilt(app, from: $0) } ?? true
        return RouterState(app: app, isInstalled: isInstalled, isRunning: mac.routerProcesses.isRunning(app),
                           defaultBrowser: mac.defaultBrowser.state, differsFromShipped: isInstalled && !isCurrent)
    }

    public func askToBeTheDefaultBrowser() throws -> DefaultBrowserState {
        try mac.ordinaryUser.require()
        guard RouterApp.isRouter(locations.routerApp) else {
            throw Problem("the link router is not installed. Install it first.")
        }
        do {
            try mac.webLinkOpeners.askToOpenWebLinks(with: locations.routerApp)
        } catch {
            guard mac.defaultBrowser.state == .router else {
                throw Problem("macOS did not make \(RouterApp.name) the default browser: \(error.localizedDescription)")
            }
        }
        return mac.defaultBrowser.state
    }

    public func turnOn(installing linkRouter: URL) throws -> RouterTurnedOn {
        try requireOrdinaryUserAndOwnFolders()
        return try mac.operationLog.logged("Installing the link router") {
            output.line("Building and signing the router app.")
            return try RouterInstall(mac: mac).install(linkRouter)
        }
    }

    public func turnOff(userSaysAnotherBrowserIsTheDefault: Bool) throws -> RouterTurnedOff {
        try requireOrdinaryUserAndOwnFolders()
        return try mac.operationLog.logged("Removing the link router") {
            if Files.existsEvenAsLink(locations.routerApp) {
                try requireAnotherDefaultBrowser(confirmedByUser: userSaysAnotherBrowserIsTheDefault)
            }
            let wasFound = try RouterRemoval(mac: mac).removeApp()
            let settings = Files.existsEvenAsLink(locations.router) ? locations.router : nil
            return RouterTurnedOff(app: locations.routerApp, appWasFound: wasFound, keptSettingsFolder: settings)
        }
    }

    private var locations: Locations { mac.locations }

    private func requireOrdinaryUserAndOwnFolders() throws {
        try mac.ordinaryUser.require()
        try mac.ownFolders.require()
    }

    private func requireAnotherDefaultBrowser(confirmedByUser isConfirmed: Bool) throws {
        switch mac.defaultBrowser.state {
        case .router:
            throw Problem("\(StopReason.routerIsDefaultBrowser.sentence) Nothing was changed.")
        case .unknown where !isConfirmed:
            throw Problem("the default browser could not be read and was not confirmed. Nothing was changed.")
        case .unknown, .anotherBrowser:
            return
        }
    }
}
