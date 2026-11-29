import AppKit
import SplitterCore

enum SendResult {
    case sent
    case noAnswer
    case failed(Int)
}

enum BraveEvents {
    static func automationAnswer(ask: Bool) -> OSStatus {
        var target = AEAddressDesc()
        var bytes = Array(Brave.bundleIdentifier.utf8)
        let made = AECreateDesc(typeApplicationBundleID, &bytes, bytes.count, &target)
        if made != noErr { return OSStatus(made) }
        let status = AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, ask)
        AEDisposeDesc(&target)
        return OSStatus(status)
    }

    static func sendGetURL(_ text: String, to pid: pid_t) -> SendResult {
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kInternetEventClass),
            eventID: AEEventID(kAEGetURL),
            targetDescriptor: NSAppleEventDescriptor(processIdentifier: pid),
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(NSAppleEventDescriptor(string: text), forKeyword: keyDirectObject)
        do {
            let reply = try event.sendEvent(options: [.waitForReply, .canInteract], timeout: 3)
            if let code = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value, code != 0 {
                return .failed(Int(code))
            }
            return .sent
        } catch {
            let code = (error as NSError).code
            return code == Int(errAETimeout) ? .noAnswer : .failed(code)
        }
    }
}
