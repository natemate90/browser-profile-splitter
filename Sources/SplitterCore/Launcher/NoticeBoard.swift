import CryptoKit
import Foundation

struct DailyNotice {
    let text: String
    let stampName: String
    let identity: String
}

struct NoticeStamp: Equatable {
    let file: URL
    let content: String
}

struct Notice: Equatable {
    let text: String
    let stampToWriteWhenShown: NoticeStamp?
}

struct NoticeBoard {
    let locations: Locations
    let log: LogFile

    func noticeUnlessShownToday(_ notice: DailyNotice, at now: Date) -> Notice? {
        let stamp = locations.notice(notice.stampName)
        let key = fingerprint(of: notice.identity)
        let seconds = Timestamp.wholeSeconds(now)
        if let last = lastShowing(recordedIn: stamp), last.key == key, seconds - last.time < UpdateWatch.oneDay {
            return nil
        }
        return Notice(text: notice.text, stampToWriteWhenShown: NoticeStamp(file: stamp, content: "\(key) \(seconds)\n"))
    }

    func noticeUnlessAnnounced(_ text: String, about version: Version, readyFor profile: ProfileName) -> Notice? {
        let stamp = locations.notice("restart-\(profile.text)")
        if Files.firstLine(of: stamp) == version.description { return nil }
        return Notice(text: text, stampToWriteWhenShown: NoticeStamp(file: stamp, content: "\(version)\n"))
    }

    func recordUpdaterStart(unlessWithin pause: Int, at now: Date) -> Bool {
        let stamp = locations.notice("started")
        let seconds = Timestamp.wholeSeconds(now)
        let lastStart = SecondsText.value(Files.firstLine(of: stamp) ?? "")
        if seconds - lastStart < pause { return false }
        return record(NoticeStamp(file: stamp, content: "\(seconds)\n"))
    }

    @discardableResult
    func record(_ stamp: NoticeStamp) -> Bool {
        do {
            try Files.write(stamp.content, to: stamp.file)
            return true
        } catch {
            log.record("Could not write \(stamp.file.path): \(error.localizedDescription)")
            return false
        }
    }

    private func lastShowing(recordedIn stamp: URL) -> (key: String, time: Int)? {
        let fields = (Files.firstLine(of: stamp) ?? "").split(separator: " ").map(String.init)
        guard fields.count == 2 else { return nil }
        return (key: fields[0], time: SecondsText.value(fields[1]))
    }

    private func fingerprint(of text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
