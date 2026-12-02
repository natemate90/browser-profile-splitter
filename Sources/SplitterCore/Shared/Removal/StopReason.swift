import Foundation

public enum StopReason: Equatable {
    case profileIsRunning(ProfileName, Browser)
    case updateIsRunning
    case routerIsDefaultBrowser

    public var sentence: String {
        switch self {
        case .profileIsRunning(let profile, let browser):
            return "\(browser.title(of: profile)) is running. Quit it first."
        case .updateIsRunning:
            return "An update run is in progress. Wait until it has finished."
        case .routerIsDefaultBrowser:
            return "Brave Link Router is still the default browser. Open System Settings, then Desktop & Dock. "
                + "Set \"Default web browser\" to another browser."
        }
    }
}
