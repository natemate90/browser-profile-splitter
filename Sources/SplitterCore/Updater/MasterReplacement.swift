import Foundation

struct MasterReplacement {
    static let leastFreeBytes = 3_221_225_472

    let locations: Locations
    let servers: BraveServers
    let images: DiskImages
    let verifier: SignatureVerifier
    let check: MasterCheck
    let masterFolder: MasterFolder
    let messages: UpdaterMessages
    let system: UpdaterSystem
    let stop: StopRequest

    func replaceMaster(with announcement: Announcement, newerThan current: BraveVersion?) throws -> BraveVersion {
        let subject = MasterCheck.Subject.download(of: announcement, replacing: current)
        try makeFolders()
        try requireFreeSpace()
        let work = try UpdateWorkFolder(in: locations, images: images, messages: messages)
        defer { work.discard() }
        try download(announcement, to: work.image)
        try stop.check()
        try requireSignedByBrave(work.image)
        let app = try work.attachImage()
        try stop.check()
        let version = try requireGenuine(app, as: subject, orStopSaying: "the downloaded Brave was refused.")
        messages.say("The app in the disk image passes every check. It is \(version).")
        try stop.check()
        try makeMaster(fromCopyOf: app, checkedAs: subject)
        return version
    }

    private func makeMaster(fromCopyOf app: URL, checkedAs subject: MasterCheck.Subject) throws {
        let copy = masterFolder.placeForIncomingCopy
        do {
            try copyOut(app, to: copy)
            _ = try requireGenuine(copy, as: subject, orStopSaying: "the copy of the downloaded Brave was refused.")
            try stop.check()
            try masterFolder.replaceMaster(with: copy)
        } catch {
            masterFolder.discard(copy)
            throw error
        }
    }

    private func makeFolders() throws {
        do {
            try FileManager.default.createDirectory(at: locations.master, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: locations.updateWork, withIntermediateDirectories: true)
        } catch {
            throw UpdateStop.failed("could not create folders under \(locations.base.path).")
        }
    }

    private func requireFreeSpace() throws {
        guard let free = system.freeBytes(locations.base), free >= MasterReplacement.leastFreeBytes else {
            throw UpdateStop.failed("less than 3 GB is free on the disk. Nothing was downloaded.")
        }
    }

    private func download(_ announcement: Announcement, to image: URL) throws {
        messages.say("Downloading \(announcement.megabytes) MB from \(announcement.address.absoluteString). "
            + "This can take a few minutes.")
        try servers.download(announcement, to: image) { [messages] bytes in
            messages.output.downloadProgress(bytes, announcement.size)
        }
        guard Files.isFileNotLink(image) else {
            throw UpdateStop.failed("the download did not produce a file.")
        }
        let size = Files.size(of: image)
        guard size == announcement.size else {
            throw UpdateStop.failed("check failed: download size (got \(size.map(String.init) ?? "nothing") bytes, "
                + "Brave announced \(announcement.size)).")
        }
    }

    private func requireSignedByBrave(_ image: URL) throws {
        do {
            try verifier.verify(image, meeting: Brave.notarizedDiskImage)
        } catch {
            messages.record("The signature check of the disk image said: \(error.localizedDescription)")
            throw imageNotFromBrave
        }
        guard verifier.signer(of: image)?.team == Brave.teamIdentifier else { throw imageNotFromBrave }
    }

    private var imageNotFromBrave: UpdateStop {
        .failed("check failed: disk image signature (the image is not signed by Brave's team "
            + "\(Brave.teamIdentifier) and notarized). It was not opened.")
    }

    private func requireGenuine(_ app: URL, as subject: MasterCheck.Subject,
                                orStopSaying summary: String) throws -> BraveVersion {
        switch check.verdict(on: app, as: subject) {
        case .genuine(let version):
            return version
        case .refused(let failedChecks):
            throw UpdateStop.failed("\(summary) Failed checks: \(failedChecks).")
        }
    }

    private func copyOut(_ app: URL, to copy: URL) throws {
        do {
            try FileManager.default.copyItem(at: app, to: copy)
        } catch {
            messages.record("Copying \(app.path) said: \(error.localizedDescription)")
            throw UpdateStop.failed("could not copy the app out of the disk image.")
        }
    }
}
