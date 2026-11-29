import Foundation

public struct RouterSettings {
    public static let usualSwitcherSeconds = 5.0
    public static let switcherSecondsRule = "switcher time is a number from 0 to 5, with three decimals at most."

    let folder: URL

    public init() {
        self.init(folder: Locations.ofCurrentUser.router)
    }

    init(folder: URL) {
        self.folder = folder
    }

    public var switcherSeconds: Double {
        guard let text = SmallTextFile.firstLine(of: secondsFile),
              text.wholeMatch(of: #/[0-9]([.,][0-9]{1,3})?/#) != nil,
              let value = Double(text.replacingOccurrences(of: ",", with: ".")),
              value <= 5 else { return RouterSettings.usualSwitcherSeconds }
        return value
    }

    public var profileOrder: [ProfileName] {
        SmallTextFile.lines(of: orderFile).compactMap { ProfileName($0) }
    }

    public var defaultProfile: ProfileName? {
        SmallTextFile.firstLine(of: defaultProfileFile).flatMap { ProfileName($0) }
    }

    public func setSwitcherSeconds(_ seconds: Double) throws {
        let thousandths = (seconds * 1000).rounded()
        guard seconds >= 0, seconds <= 5, abs(seconds * 1000 - thousandths) < 0.000_001 else {
            throw Problem("the \(RouterSettings.switcherSecondsRule)")
        }
        try SmallTextFile.replace(secondsFile, with: RouterSettings.text(ofThousandths: Int(thousandths)) + "\n")
    }

    public func setProfileOrder(_ profiles: [ProfileName]) throws {
        try store(profiles.map { $0.text + "\n" }.joined(), in: orderFile)
    }

    public func setDefaultProfile(_ profile: ProfileName?) throws {
        try store(profile.map { $0.text + "\n" } ?? "", in: defaultProfileFile)
    }

    static func text(ofThousandths thousandths: Int) -> String {
        let whole = thousandths / 1000
        let decimals = String(format: "%03d", thousandths % 1000).replacing(#/0+$/#, with: "")
        return decimals.isEmpty ? String(whole) : "\(whole).\(decimals)"
    }

    private var secondsFile: URL { folder.appendingPathComponent("switcher-seconds") }
    private var orderFile: URL { folder.appendingPathComponent("order") }
    private var defaultProfileFile: URL { folder.appendingPathComponent("default-copy") }

    private func store(_ text: String, in file: URL) throws {
        guard !text.isEmpty else {
            return try removeUnlessMissing(file)
        }
        try SmallTextFile.replace(file, with: text)
    }

    private func removeUnlessMissing(_ file: URL) throws {
        guard Files.existsEvenAsLink(file) else { return }
        try FileManager.default.removeItem(at: file)
    }
}
