import Foundation
import SplitterCore

struct Core {
    let shipped: ShippedPrograms
    let profiles: (@escaping MessageSink) -> ProfileService
    let router: (@escaping MessageSink) -> RouterService
    let updates: (@escaping MessageSink) -> UpdateService
    let uninstall: (@escaping MessageSink) -> UninstallService

    static func real(shipping shipped: ShippedPrograms) -> Core {
        Core(shipped: shipped, profiles: { Profiles(messages: $0) }, router: { RouterSetup(messages: $0) },
             updates: { Updates(messages: $0) }, uninstall: { Uninstall(messages: $0) })
    }
}
