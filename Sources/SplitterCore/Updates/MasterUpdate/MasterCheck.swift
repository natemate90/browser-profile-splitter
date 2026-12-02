import Foundation

struct MasterCheck {
    enum Subject {
        case installedMaster
        case download(of: Announcement, replacing: BraveVersion?)
    }

    enum Verdict {
        case genuine(BraveVersion)
        case refused(failedChecks: String)
    }

    let verifier: SignatureVerifier
    let gatekeeper: Gatekeeper
    let messages: UpdaterMessages

    func verdict(on app: URL, as subject: Subject) -> Verdict {
        if let problem = folderProblem(of: app) {
            return .refused(failedChecks: problem)
        }
        let bundleIdentifier = InfoPlist.text("CFBundleIdentifier", ofApp: app)
        let version = BraveVersion.ofApp(at: app)
        let build = BraveVersion.buildNumber(ofApp: app)
        let signingProblems = signingProblems(of: app, namedInItsInfoPlist: bundleIdentifier)
        guard let version, let build else {
            return refused(signingProblems + ["version (the app's version numbers cannot be read)"])
        }
        let problems = signingProblems + versionProblems(of: version, build, as: subject)
        return problems.isEmpty ? .genuine(version) : refused(problems)
    }

    private func refused(_ problems: [String]) -> Verdict {
        .refused(failedChecks: problems.joined(separator: "; "))
    }

    private func folderProblem(of app: URL) -> String? {
        guard Files.isFolderNotLink(app) else {
            return "app folder (it is a link or not a folder)"
        }
        guard Files.isFolderNotLink(app.appendingPathComponent("Contents")),
              Files.isFileNotLink(InfoPlist.file(ofApp: app)) else {
            return "app folder (its Info.plist is missing or is a link)"
        }
        guard (try? BrowserBundleCheck.requireFolderHoldingOnlyContents(at: app)) != nil else {
            return "app folder (it holds more than its Contents folder)"
        }
        return nil
    }

    private func signingProblems(of app: URL, namedInItsInfoPlist bundleIdentifier: String?) -> [String] {
        let signer = verifier.signer(of: app)
        let gatekeeperProblem = gatekeeper.problem(with: app)
        let signatureProblem = signatureProblem(of: app)
        return [gatekeeperProblem, signatureProblem, wrongTeam(of: signer),
                wrongBundle(bundleIdentifier, signedAs: signer)].compactMap { $0 }
    }

    private func signatureProblem(of app: URL) -> String? {
        do {
            try verifier.verify(app, meeting: Brave.notarizedApp)
            return nil
        } catch {
            messages.record("The signature check of \(app.path) said: \(error.localizedDescription)")
            return "code signature (it is broken, or it is not Brave's notarized Developer ID signature)"
        }
    }

    private func wrongTeam(of signer: CodeSigner?) -> String? {
        signer?.team == Brave.teamIdentifier ? nil : "team id (it is not \(Brave.teamIdentifier))"
    }

    private func wrongBundle(_ bundleIdentifier: String?, signedAs signer: CodeSigner?) -> String? {
        let isNamedBrave = bundleIdentifier == Brave.bundleIdentifier
        let isSignedAsBrave = signer?.identifier == Brave.bundleIdentifier
        return isNamedBrave && isSignedAsBrave ? nil : "bundle id (it is not \(Brave.bundleIdentifier))"
    }

    private func versionProblems(of version: BraveVersion, _ build: String, as subject: Subject) -> [String] {
        switch subject {
        case .installedMaster:
            return []
        case .download(let announcement, let master):
            return [unannounced(version, build, announcement), downgrade(to: version, from: master)].compactMap { $0 }
        }
    }

    private func unannounced(_ version: BraveVersion, _ build: String, _ announcement: Announcement) -> String? {
        guard version.announcedAs != announcement.version || build != announcement.build else { return nil }
        return "version (the app is \(version) build \(build), "
            + "announced was \(announcement.version) build \(announcement.build))"
    }

    private func downgrade(to version: BraveVersion, from master: BraveVersion?) -> String? {
        guard let master, version.number <= master.number else { return nil }
        return "no downgrade (the app is \(version), the master already is \(master))"
    }
}
