import Foundation

public enum RuleMatch: String {
    case site
    case none
    case missingProfile = "missing-profile"
}

public struct Click: Equatable {
    public let link: String
    public let copy: String
    public let found: String
    public let way: String
    public let outcome: String
    public let picked: String
    public let rule: RuleMatch

    public init(link: String, copy: String, found: String, way: String, outcome: String, picked: String,
                rule: RuleMatch) {
        self.link = link
        self.copy = copy
        self.found = found
        self.way = way
        self.outcome = outcome
        self.picked = picked
        self.rule = rule
    }

    var text: String {
        "link=\(link) copy=\"\(copy)\" found=\(found) way=\(way) outcome=\(outcome) picked=\(picked) "
            + "rule=\(rule.rawValue)"
    }

    public func line(at time: Date) -> String {
        "\(Timestamp.readable(time)) \(text)\n"
    }
}

public final class ClickLog {
    public static let largestSize = 512 * 1024

    private let places: RouterPlaces
    private let lock = NSLock()

    public init(places: RouterPlaces) {
        self.places = places
    }

    public func record(_ click: Click, at time: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        try? LogFile(places.log, startingAfreshAbove: ClickLog.largestSize).write(click.text, at: time)
        try? SmallTextFile.replace(places.lastClick, with: click.line(at: time))
    }
}
