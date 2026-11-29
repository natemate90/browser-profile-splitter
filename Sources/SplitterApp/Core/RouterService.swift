import Foundation
import SplitterCore

protocol RouterService {
    var settings: RouterSettings { get }
    func state(comparedWith shippedLinkRouter: URL?) throws -> RouterState
    func turnOn(installing linkRouter: URL) throws -> RouterTurnedOn
    func turnOff(userSaysAnotherBrowserIsTheDefault: Bool) throws -> RouterTurnedOff
    func askToBeTheDefaultBrowser() throws -> DefaultBrowserState
}

extension RouterSetup: RouterService {}
