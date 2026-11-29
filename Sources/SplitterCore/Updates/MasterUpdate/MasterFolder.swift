import Foundation

struct MasterFolder {
    private let locations: Locations
    private let messages: UpdaterMessages
    private let files = FileManager.default
    private let processID = ProcessInfo.processInfo.processIdentifier

    init(locations: Locations, messages: UpdaterMessages) {
        self.locations = locations
        self.messages = messages
    }

    var holdsAMaster: Bool { Files.existsEvenAsLink(locations.masterApp) }
    var placeForIncomingCopy: URL { locations.incomingMaster(madeByProcess: processID) }

    func tidyUpAfterInterruptedRuns() {
        entries(startingWith: Locations.incomingMasterStart).forEach(discard)
        for movedAside in entries(startingWith: Locations.previousMasterStart) {
            if putBackOrDiscard(movedAside) {
                messages.say("Put back the master that an interrupted run had moved aside.")
            }
        }
    }

    func replaceMaster(with copy: URL) throws {
        let old = try moveOldMasterAside()
        do {
            try files.moveItem(at: copy, to: locations.masterApp)
        } catch {
            throw UpdateStop.failed("could not put the new master in place." + (old.map(sayingWhereTheOldMasterIs) ?? ""))
        }
        if let old { discard(old) }
    }

    func discard(_ leftover: URL) {
        guard Files.existsEvenAsLink(leftover) else { return }
        do {
            try files.removeItem(at: leftover)
        } catch {
            messages.record("Could not remove \(leftover.path). You can delete it by hand.")
        }
    }

    private func moveOldMasterAside() throws -> URL? {
        guard holdsAMaster else { return nil }
        let aside = locations.previousMaster(movedByProcess: processID)
        do {
            try files.moveItem(at: locations.masterApp, to: aside)
            return aside
        } catch {
            throw UpdateStop.failed("could not move the old master aside. It is still in place.")
        }
    }

    private func sayingWhereTheOldMasterIs(afterPuttingBack old: URL) -> String {
        putBackOrDiscard(old) ? " The old master was put back." : " The old master could not be put back."
    }

    private func putBackOrDiscard(_ movedAside: URL) -> Bool {
        guard !holdsAMaster, Files.isFolderNotLink(movedAside) else {
            discard(movedAside)
            return false
        }
        do {
            try files.moveItem(at: movedAside, to: locations.masterApp)
            return true
        } catch {
            messages.warn("Warning: the old master could not be put back. It is at \(movedAside.path).")
            return false
        }
    }

    private func entries(startingWith start: String) -> [URL] {
        let names = (try? files.contentsOfDirectory(atPath: locations.master.path)) ?? []
        return names.filter { $0.hasPrefix(start) }.sorted().map { locations.master.appendingPathComponent($0) }
    }
}
