import AppKit

let braveBundleID = "com.brave.Browser"
let plainBravePath = "/Applications/Brave Browser.app"
let lsappinfoPath = "/usr/bin/lsappinfo"
let coffeeAddress = "https://buymeacoffee.com/natemate90"
let defaultSwitcherSeconds = 5.0

enum Folders {
    static let base = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/BraveProfiles", isDirectory: true)
    static let apps = base.appendingPathComponent("apps.noindex", isDirectory: true).path
    static let data = base.appendingPathComponent("data", isDirectory: true).path
    static let router = base.appendingPathComponent("router", isDirectory: true).path
    static let log = router + "/router.log"
    static let oldLog = router + "/router.log.1"
    static let lastClick = router + "/last-click"
    static let lastUsed = router + "/last-used"
    static let defaultCopy = router + "/default-copy"
    static let order = router + "/order"
    static let switcherSeconds = router + "/switcher-seconds"
    static let icons = base.appendingPathComponent("icons", isDirectory: true).path
}

func isRealFolder(_ path: String, mustBeMine: Bool) -> Bool {
    guard let info = try? FileManager.default.attributesOfItem(atPath: path) else { return false }
    guard info[.type] as? FileAttributeType == .typeDirectory else { return false }
    if mustBeMine {
        guard let owner = info[.ownerAccountID] as? NSNumber, owner.uint32Value == getuid() else {
            return false
        }
    }
    return true
}

func readFirstLine(_ path: String) -> String? {
    guard let info = try? FileManager.default.attributesOfItem(atPath: path),
          info[.type] as? FileAttributeType == .typeRegular,
          let size = info[.size] as? NSNumber, size.intValue <= 4096,
          let data = FileManager.default.contents(atPath: path),
          let text = String(data: data, encoding: .utf8) else { return nil }
    let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    return trimmed.isEmpty ? nil : trimmed
}

func readLines(_ path: String) -> [String] {
    guard let info = try? FileManager.default.attributesOfItem(atPath: path),
          info[.type] as? FileAttributeType == .typeRegular,
          let size = info[.size] as? NSNumber, size.intValue <= 4096,
          let data = FileManager.default.contents(atPath: path),
          let text = String(data: data, encoding: .utf8) else { return [] }
    return text.split(whereSeparator: \.isNewline)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty }
}

func isValidProfileName(_ name: String) -> Bool {
    name.range(of: "^[A-Za-z0-9][A-Za-z0-9 -]{0,30}$", options: .regularExpression) != nil
}

func switcherSeconds() -> Double {
    guard let text = readFirstLine(Folders.switcherSeconds) else { return defaultSwitcherSeconds }
    guard text.range(of: "^[0-9]([.,][0-9]{1,3})?$", options: .regularExpression) != nil,
          let value = Double(text.replacingOccurrences(of: ",", with: ".")),
          value <= 5 else { return defaultSwitcherSeconds }
    return value
}

struct BraveCopy {
    let appPath: String
    let dataPath: String?

    var label: String {
        ((appPath as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    static func usable(_ path: String) -> BraveCopy? {
        guard path.hasPrefix("/") else { return nil }
        let clean = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL.path
        if clean == plainBravePath {
            return isRealFolder(clean, mustBeMine: false) ? BraveCopy(appPath: clean, dataPath: nil) : nil
        }
        let parts = clean as NSString
        guard parts.deletingLastPathComponent == Folders.apps else { return nil }
        let file = parts.lastPathComponent
        guard file.hasPrefix("Brave "), file.hasSuffix(".app") else { return nil }
        let name = String(file.dropFirst(6).dropLast(4))
        guard isValidProfileName(name) else { return nil }
        let data = Folders.data + "/" + name
        guard isRealFolder(clean, mustBeMine: false), isRealFolder(data, mustBeMine: true) else {
            return nil
        }
        return BraveCopy(appPath: clean, dataPath: data)
    }

    static func named(_ name: String) -> BraveCopy? {
        guard isValidProfileName(name) else { return nil }
        return usable(Folders.apps + "/Brave " + name + ".app")
    }

    var shortName: String {
        dataPath == nil ? "Brave" : String(label.dropFirst(6))
    }

    static func installed() -> [BraveCopy] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: Folders.apps)) ?? []
        var copies = files.compactMap { usable(Folders.apps + "/" + $0) }
        copies.sort { first, second in
            let order = first.shortName.caseInsensitiveCompare(second.shortName)
            if order == .orderedSame { return first.shortName < second.shortName }
            return order == .orderedAscending
        }
        var ordered: [BraveCopy] = []
        for name in readLines(Folders.order) where isValidProfileName(name) {
            if let index = copies.firstIndex(where: {
                $0.shortName.caseInsensitiveCompare(name) == .orderedSame
            }) {
                ordered.append(copies.remove(at: index))
            }
        }
        return ordered + copies
    }
}

struct RunningBrave {
    let app: NSRunningApplication
    let copy: BraveCopy

    static func check(_ app: NSRunningApplication) -> RunningBrave? {
        guard !app.isTerminated,
              let id = app.bundleIdentifier,
              id.caseInsensitiveCompare(braveBundleID) == .orderedSame,
              let path = app.bundleURL?.path,
              let copy = BraveCopy.usable(path) else { return nil }
        return RunningBrave(app: app, copy: copy)
    }

    static func check(pid: pid_t, path: String) -> RunningBrave? {
        guard let app = NSRunningApplication(processIdentifier: pid),
              let found = check(app),
              found.copy.appPath == path else { return nil }
        return found
    }
}

struct Link {
    let text: String
    let summary: String

    init?(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.count <= 65536,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased() else { return nil }
        let full = url.absoluteString
        guard !full.unicodeScalars.contains(where: { $0.value < 0x21 || $0.value == 0x7F }) else {
            return nil
        }
        switch scheme {
        case "http", "https":
            guard let host = url.host, !host.isEmpty else { return nil }
            summary = scheme + "://" + Link.safe(host, limit: 253)
        case "file":
            guard url.path.hasPrefix("/") else { return nil }
            summary = "file://"
        default:
            return nil
        }
        text = full
    }

    static func safe(_ value: String, limit: Int) -> String {
        let allowed = CharacterSet(charactersIn:
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_:[]+")
        let kept = value.unicodeScalars.filter { allowed.contains($0) }.prefix(limit)
        return String(String.UnicodeScalarView(kept))
    }

    static func schemeOnly(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let colon = trimmed.firstIndex(of: ":") else { return "none" }
        let scheme = String(trimmed[..<colon])
        let isScheme = scheme.range(of: "^[A-Za-z][A-Za-z0-9+.-]{0,19}$", options: .regularExpression) != nil
        return isScheme ? scheme.lowercased() : "none"
    }
}

final class ClickLog {
    private let lock = NSLock()
    private let stamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    func record(link: String, copy: String, found: String, way: String, outcome: String,
                picked: String) {
        lock.lock()
        defer { lock.unlock() }
        let line = stamp.string(from: Date())
            + " link=" + link
            + " copy=\"" + copy + "\""
            + " found=" + found
            + " way=" + way
            + " outcome=" + outcome
            + " picked=" + picked + "\n"
        guard let bytes = line.data(using: .utf8) else { return }
        let files = FileManager.default
        try? files.createDirectory(atPath: Folders.router, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
        if let info = try? files.attributesOfItem(atPath: Folders.log),
           let size = info[.size] as? NSNumber, size.intValue > 512 * 1024 {
            try? files.removeItem(atPath: Folders.oldLog)
            try? files.moveItem(atPath: Folders.log, toPath: Folders.oldLog)
        }
        if !files.fileExists(atPath: Folders.log) {
            files.createFile(atPath: Folders.log, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        if let handle = FileHandle(forWritingAtPath: Folders.log) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: bytes)
            try? handle.close()
        }
        writeSmallFile(Folders.lastClick, bytes)
    }
}

func writeSmallFile(_ path: String, _ bytes: Data) {
    let files = FileManager.default
    try? files.createDirectory(atPath: Folders.router, withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
    guard (try? bytes.write(to: URL(fileURLWithPath: path), options: .atomic)) != nil else { return }
    try? files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
}

final class OutputBox {
    var data = Data()
}

func runTool(_ path: String, _ arguments: [String], seconds: Double) -> String? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    process.standardInput = FileHandle.nullDevice
    do { try process.run() } catch { return nil }
    let box = OutputBox()
    let done = DispatchSemaphore(value: 0)
    DispatchQueue.global(qos: .userInitiated).async {
        box.data = pipe.fileHandleForReading.readDataToEndOfFile()
        done.signal()
    }
    if done.wait(timeout: .now() + seconds) == .timedOut {
        process.terminate()
        return nil
    }
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { return nil }
    return String(data: box.data, encoding: .utf8)
}

func serialNumbers(in text: String) -> [String] {
    guard let pattern = try? NSRegularExpression(pattern: "ASN:0x[0-9a-fA-F]+-0x[0-9a-fA-F]+") else {
        return []
    }
    let whole = NSRange(text.startIndex..., in: text)
    return pattern.matches(in: text, range: whole).compactMap { match in
        Range(match.range, in: text).map { String(text[$0]) }
    }
}

func frontmostProcess(among wanted: Set<pid_t>) -> pid_t? {
    guard let list = runTool(lsappinfoPath, ["visibleProcessList"], seconds: 2) else { return nil }
    let ordered = serialNumbers(in: list)
    guard !ordered.isEmpty else { return nil }
    var candidates = ordered
    if let found = runTool(lsappinfoPath, ["find", "bundleid=" + braveBundleID], seconds: 2) {
        let braves = Set(serialNumbers(in: found))
        let narrowed = ordered.filter { braves.contains($0) }
        if !narrowed.isEmpty { candidates = narrowed }
    }
    for serial in candidates.prefix(48) {
        guard let info = runTool(lsappinfoPath, ["info", "-only", "pid", serial + ":"], seconds: 2),
              let range = info.range(of: "\"pid\"\\s*=\\s*[0-9]+", options: .regularExpression),
              let pid = pid_t(info[range].filter(\.isNumber)) else { continue }
        if wanted.contains(pid) { return pid }
    }
    return nil
}

final class Tracker {
    private let lock = NSLock()
    private var records: [(pid: pid_t, path: String)] = []
    private var savedPath: String?

    func note(_ app: NSRunningApplication) {
        guard let brave = RunningBrave.check(app) else { return }
        let pid = app.processIdentifier
        let path = brave.copy.appPath
        lock.lock()
        records.removeAll { $0.pid == pid }
        records.insert((pid: pid, path: path), at: 0)
        if records.count > 16 { records.removeLast(records.count - 16) }
        let changed = savedPath != path
        savedPath = path
        lock.unlock()
        if changed, let bytes = (path + "\n").data(using: .utf8) {
            writeSmallFile(Folders.lastUsed, bytes)
        }
    }

    func newestLive() -> RunningBrave? {
        lock.lock()
        let snapshot = records
        lock.unlock()
        for record in snapshot {
            if let brave = RunningBrave.check(pid: record.pid, path: record.path) { return brave }
        }
        return nil
    }
}

func automationAnswer(ask: Bool) -> OSStatus {
    var target = AEAddressDesc()
    var bytes = Array(braveBundleID.utf8)
    let made = AECreateDesc(typeApplicationBundleID, &bytes, bytes.count, &target)
    if made != noErr { return OSStatus(made) }
    let status = AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, ask)
    AEDisposeDesc(&target)
    return OSStatus(status)
}

enum SendResult {
    case sent
    case noAnswer
    case failed(Int)
}

func sendGetURL(_ text: String, to pid: pid_t) -> SendResult {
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

struct SwitcherItem {
    let number: Int
    let name: String
    let isDefault: Bool
    let icon: NSImage?
}

struct SwitcherChoice {
    let copy: BraveCopy
    let pid: pid_t?
}

@MainActor
enum IconStore {
    private static var cache: [String: NSImage] = [:]

    static func picture(_ path: String) -> NSImage? {
        guard let info = try? FileManager.default.attributesOfItem(atPath: path),
              info[.type] as? FileAttributeType == .typeRegular,
              let size = info[.size] as? NSNumber, size.intValue <= 16 * 1024 * 1024 else {
            return nil
        }
        let changed = (info[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let key = path + "|\(changed)|\(size.intValue)"
        if let known = cache[key] { return known }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 256
        ]
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let image = NSImage(cgImage: small, size: NSSize(width: 64, height: 64))
        cache[key] = image
        return image
    }

    static func icon(for copy: BraveCopy) -> NSImage {
        if copy.dataPath != nil,
           let custom = picture(Folders.icons + "/" + copy.shortName + ".png") {
            return custom
        }
        return NSWorkspace.shared.icon(forFile: copy.appPath)
    }
}

final class SwitcherView: NSView {
    private let items: [SwitcherItem]
    private let defaultName: String
    private let tileWidth: CGFloat
    private let iconSide: CGFloat
    private let edge: CGFloat = 14
    private let gap: CGFloat = 4
    private let tileHeight: CGFloat = 134
    var onClick: ((Int) -> Void)?
    var onCoffee: (() -> Void)?
    var isPaused = false {
        didSet { if isPaused != oldValue { needsDisplay = true } }
    }
    var fraction: CGFloat = 1 {
        didSet { setNeedsDisplay(barTrack.insetBy(dx: -2, dy: -2)) }
    }

    init(items: [SwitcherItem], defaultName: String, maxWidth: CGFloat) {
        self.items = items
        self.defaultName = defaultName
        let count = CGFloat(max(items.count, 1))
        let room = (maxWidth - 2 * edge - (count - 1) * gap) / count
        tileWidth = max(64, min(108, room.rounded(.down)))
        iconSide = min(60, tileWidth - 28)
        let width = 2 * edge + count * tileWidth + (count - 1) * gap
        let height = edge + tileHeight + 10 + 16 + 6 + 14 + 10 + 4 + edge
        super.init(frame: NSRect(x: 0, y: 0, width: max(width, 300), height: height))
    }

    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var rowStart: CGFloat {
        let count = CGFloat(max(items.count, 1))
        return ((bounds.width - count * tileWidth - (count - 1) * gap) / 2).rounded()
    }

    private func tileRect(_ index: Int) -> NSRect {
        NSRect(x: rowStart + CGFloat(index) * (tileWidth + gap), y: edge,
               width: tileWidth, height: tileHeight)
    }

    private var barTrack: NSRect {
        NSRect(x: edge + 4, y: bounds.height - edge - 4, width: bounds.width - 2 * edge - 8, height: 4)
    }

    private var coffeeText: NSAttributedString {
        NSAttributedString(string: "\u{2615} Buy me a coffee", attributes: [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.linkColor
        ])
    }

    private var coffeeRect: NSRect {
        let size = coffeeText.size()
        return NSRect(x: ((bounds.width - size.width) / 2).rounded(), y: edge + tileHeight + 10 + 16 + 6,
                      width: size.width.rounded(.up), height: 14)
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if coffeeRect.insetBy(dx: -6, dy: -3).contains(point) {
            onCoffee?()
            return
        }
        for index in items.indices where tileRect(index).contains(point) {
            onClick?(index)
            return
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let body = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 18, yRadius: 18)
        NSColor.windowBackgroundColor.setFill()
        body.fill()
        NSColor.labelColor.withAlphaComponent(0.18).setStroke()
        body.lineWidth = 1
        body.stroke()
        for (index, item) in items.enumerated() { drawTile(item, in: tileRect(index)) }
        drawHint()
        coffeeText.draw(in: coffeeRect)
        drawBar()
    }

    private func drawTile(_ item: SwitcherItem, in tile: NSRect) {
        let accent = NSColor.controlAccentColor
        if item.isDefault {
            let frame = NSBezierPath(roundedRect: tile.insetBy(dx: 1, dy: 1), xRadius: 12, yRadius: 12)
            accent.withAlphaComponent(0.16).setFill()
            frame.fill()
            accent.setStroke()
            frame.lineWidth = 2
            frame.stroke()
        }
        let iconRect = NSRect(x: tile.midX - iconSide / 2, y: tile.minY + 10,
                              width: iconSide, height: iconSide)
        item.icon?.draw(in: iconRect, from: .zero, operation: .sourceOver,
                        fraction: 1, respectFlipped: true,
                        hints: [.interpolation: NSImageInterpolation.high.rawValue])

        let centred = NSMutableParagraphStyle()
        centred.alignment = .center
        centred.lineBreakMode = .byTruncatingTail
        let name = NSAttributedString(string: item.name, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: item.isDefault ? .semibold : .regular),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: centred
        ])
        name.draw(in: NSRect(x: tile.minX + 5, y: iconRect.maxY + 6, width: tile.width - 10, height: 16))

        let cap = NSRect(x: tile.midX - 17, y: iconRect.maxY + 28, width: 34, height: 26)
        let capPath = NSBezierPath(roundedRect: cap, xRadius: 7, yRadius: 7)
        if item.isDefault {
            accent.setFill()
            capPath.fill()
        } else {
            NSColor.labelColor.withAlphaComponent(0.10).setFill()
            capPath.fill()
            NSColor.labelColor.withAlphaComponent(0.35).setStroke()
            capPath.lineWidth = 1
            capPath.stroke()
        }
        let digitColor: NSColor = item.isDefault ? .white : .labelColor
        let font = NSFont.monospacedDigitSystemFont(ofSize: 17, weight: .bold)
        let digit = NSAttributedString(string: String(item.number), attributes: [
            .font: font,
            .foregroundColor: digitColor,
            .paragraphStyle: centred
        ])
        let lineHeight = (font.ascender - font.descender).rounded(.up)
        digit.draw(in: NSRect(x: cap.minX, y: cap.midY - lineHeight / 2 - 0.5,
                              width: cap.width, height: lineHeight))
    }

    private func drawHint() {
        let centred = NSMutableParagraphStyle()
        centred.alignment = .center
        centred.lineBreakMode = .byTruncatingMiddle
        let text = NSAttributedString(
            string: (isPaused ? "Paused  \u{00B7}  " : "") + "Return or Space opens " + defaultName
                + "  \u{00B7}  Esc cancels",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: centred
            ])
        text.draw(in: NSRect(x: edge, y: edge + tileHeight + 10, width: bounds.width - 2 * edge, height: 16))
    }

    private func drawBar() {
        let track = barTrack
        NSColor.labelColor.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
        let width = track.width * max(0, min(1, fraction))
        guard width > 0 else { return }
        if isPaused {
            NSColor.secondaryLabelColor.setFill()
        } else {
            NSColor.controlAccentColor.setFill()
        }
        NSBezierPath(roundedRect: NSRect(x: track.minX, y: track.minY, width: width, height: track.height),
                     xRadius: 2, yRadius: 2).fill()
    }
}

final class SwitcherPanel: NSPanel {
    private static let digitKeys: [UInt16: Int] = [
        18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9,
        83: 1, 84: 2, 85: 3, 86: 4, 87: 5, 88: 6, 89: 7, 91: 8, 92: 9
    ]
    private let view: SwitcherView
    private let numbers: [Int]
    private let seconds: Double
    private let done: (Int?, String) -> Void
    private var ticker: Timer?
    private var began: TimeInterval = 0
    private var lastTick: TimeInterval = 0
    private var used: TimeInterval = 0
    private var pointerAtStart = NSPoint.zero
    private var pointerMoved = false
    private var finished = false

    init(items: [SwitcherItem], defaultName: String, seconds: Double,
         done: @escaping (Int?, String) -> Void) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let area = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        view = SwitcherView(items: items, defaultName: defaultName, maxWidth: area.width - 40)
        numbers = items.map(\.number)
        self.seconds = seconds
        self.done = done
        let size = view.frame.size
        let frame = NSRect(x: (area.midX - size.width / 2).rounded(),
                           y: (area.midY - size.height / 2).rounded(),
                           width: size.width, height: size.height)
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        worksWhenModal = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        contentView = view
        view.onClick = { [weak self] index in self?.clicked(index) }
        view.onCoffee = { [weak self] in self?.clicked(nil) }
    }

    override var canBecomeKey: Bool { true }

    override var canBecomeMain: Bool { false }

    func present() {
        began = ProcessInfo.processInfo.systemUptime
        lastTick = began
        pointerAtStart = NSEvent.mouseLocation
        orderFrontRegardless()
        makeKey()
        let timer = Timer(timeInterval: 1.0 / 60.0, target: self, selector: #selector(tick),
                          userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func clicked(_ index: Int?) {
        let shown = ProcessInfo.processInfo.systemUptime - began
        guard began > 0, shown >= NSEvent.doubleClickInterval else { return }
        finish(index, index == nil ? "coffee" : "click")
    }

    private var pointerPauses: Bool {
        let pointer = NSEvent.mouseLocation
        if !pointerMoved {
            pointerMoved = hypot(pointer.x - pointerAtStart.x, pointer.y - pointerAtStart.y) > 4
        }
        return pointerMoved && NSMouseInRect(pointer, frame, false)
    }

    @objc private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let step = now - lastTick
        lastTick = now
        let over = pointerPauses
        view.isPaused = over
        if over { return }
        used += step
        let left = seconds - used
        if left <= 0 {
            finish(nil, "timeout")
        } else {
            view.fraction = CGFloat(left / seconds)
        }
    }

    private func finish(_ index: Int?, _ picked: String) {
        guard !finished else { return }
        finished = true
        ticker?.invalidate()
        ticker = nil
        orderOut(nil)
        done(index, picked)
    }

    override func keyDown(with event: NSEvent) {
        guard !event.isARepeat,
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return }
        switch event.keyCode {
        case 36, 76, 49:
            finish(nil, "enter")
        case 53:
            finish(nil, "cancel")
        default:
            var digit = SwitcherPanel.digitKeys[event.keyCode]
            if digit == nil, let typed = event.charactersIgnoringModifiers, typed.count == 1,
               let value = Int(typed), value >= 1 {
                digit = value
            }
            if let digit, let index = numbers.firstIndex(of: digit) {
                finish(index, "number")
            }
        }
    }
}

final class Router: @unchecked Sendable {
    private let log = ClickLog()
    private let tracker = Tracker()
    private let work = DispatchQueue(label: "local.brave-profiles.link-router.work",
                                     qos: .userInitiated, attributes: .concurrent)
    @MainActor private var waiting: [Link] = []
    @MainActor private var choosing = false
    @MainActor private var panel: SwitcherPanel?
    @MainActor private var lastOtherApp: NSRunningApplication?
    @MainActor private var appBeforePanel: NSRunningApplication?

    @MainActor func noteActivation(_ app: NSRunningApplication) {
        if app.processIdentifier != getpid() { lastOtherApp = app }
        tracker.note(app)
    }

    @MainActor private func giveFocusBack() {
        let earlier = appBeforePanel
        appBeforePanel = nil
        guard NSApp.isActive else { return }
        if let earlier, !earlier.isTerminated {
            NSApp.yieldActivation(to: earlier)
            if earlier.activate() { return }
        }
        NSApp.deactivate()
    }

    @MainActor func accept(_ raw: String) {
        guard let link = Link(raw) else {
            log.record(link: Link.schemeOnly(raw) + ":", copy: "-", found: "-", way: "none",
                       outcome: "dropped-not-http-https-or-file", picked: "none")
            return
        }
        if choosing {
            waiting.append(link)
            return
        }
        let seconds = switcherSeconds()
        if seconds > 0, runningPaths(runningBraves()).count > 1 {
            choosing = true
            waiting = [link]
            work.async {
                let (running, found) = self.findRunning()
                DispatchQueue.main.async { self.openSwitcher(running, found, seconds) }
            }
            return
        }
        work.async { self.deliver(link) }
    }

    @MainActor private func runningBraves() -> [RunningBrave] {
        NSWorkspace.shared.runningApplications.compactMap { RunningBrave.check($0) }
    }

    private func runningPaths(_ braves: [RunningBrave]) -> Set<String> {
        Set(braves.map { $0.copy.appPath })
    }

    @MainActor private func takeWaiting() -> [Link] {
        let links = waiting
        waiting = []
        choosing = false
        return links
    }

    @MainActor private func openSwitcher(_ running: RunningBrave?, _ found: String, _ seconds: Double) {
        let live = runningBraves()
        guard let running, runningPaths(live).count > 1 else {
            let links = takeWaiting()
            work.async { for link in links { self.deliver(link) } }
            return
        }
        let fallback = SwitcherChoice(copy: running.copy, pid: running.app.processIdentifier)
        func choice(_ copy: BraveCopy) -> SwitcherChoice {
            if copy.appPath == fallback.copy.appPath { return fallback }
            let match = live.first { $0.copy.appPath == copy.appPath }
            return SwitcherChoice(copy: copy, pid: match?.app.processIdentifier)
        }
        var choices = BraveCopy.installed().prefix(9).map { choice($0) }
        if choices.count < 9, let plain = live.first(where: { $0.copy.dataPath == nil }) {
            choices.append(choice(plain.copy))
        }
        if !choices.contains(where: { $0.copy.appPath == fallback.copy.appPath }) {
            if choices.count >= 9 { choices.removeLast(choices.count - 8) }
            choices.append(fallback)
        }
        let items = choices.enumerated().map { index, entry in
            SwitcherItem(number: index + 1, name: entry.copy.shortName,
                         isDefault: entry.copy.appPath == fallback.copy.appPath,
                         icon: IconStore.icon(for: entry.copy))
        }
        let made = SwitcherPanel(items: items, defaultName: fallback.copy.shortName,
                                 seconds: seconds) { [weak self] index, picked in
            self?.closeSwitcher(index.map { choices[$0] }, fallback, found, picked)
        }
        panel = made
        let front = NSWorkspace.shared.frontmostApplication
        if let front, front.processIdentifier != getpid() {
            appBeforePanel = front
        } else {
            appBeforePanel = lastOtherApp
        }
        made.present()
    }

    @MainActor private func closeSwitcher(_ chosen: SwitcherChoice?, _ fallback: SwitcherChoice,
                                          _ found: String, _ picked: String) {
        panel = nil
        var links = takeWaiting()
        if picked == "coffee", let coffee = Link(coffeeAddress) { links.append(coffee) }
        if picked == "cancel" {
            for link in links {
                log.record(link: link.summary, copy: "-", found: "-", way: "none",
                           outcome: "cancelled", picked: picked)
            }
            giveFocusBack()
            return
        }
        appBeforePanel = nil
        let target = chosen ?? fallback
        let how = chosen == nil ? found : "switcher"
        work.async { self.deliverChosen(links, target, how, picked) }
    }

    private func deliverChosen(_ links: [Link], _ target: SwitcherChoice, _ found: String,
                               _ picked: String) {
        if let running = liveInstance(target) {
            for link in links { hand(link, to: running, found: found, picked: picked) }
            return
        }
        let problem = start(target.copy, links)
        for link in links {
            log.record(link: link.summary, copy: target.copy.label, found: found, way: "start",
                       outcome: problem.map { "failed-" + $0 } ?? "started", picked: picked)
        }
    }

    private func liveInstance(_ target: SwitcherChoice) -> RunningBrave? {
        if let pid = target.pid,
           let live = RunningBrave.check(pid: pid, path: target.copy.appPath) { return live }
        let apps = DispatchQueue.main.sync { NSWorkspace.shared.runningApplications }
        return apps.compactMap { RunningBrave.check($0) }
            .first { $0.copy.appPath == target.copy.appPath }
    }

    private func deliver(_ link: Link) {
        let (running, found) = findRunning()
        guard let running else {
            startStopped(link)
            return
        }
        hand(link, to: running, found: found, picked: "none")
    }

    private func hand(_ link: Link, to running: RunningBrave, found: String, picked: String) {
        var note = ""
        var answer = automationAnswer(ask: false)
        if answer == OSStatus(errAEEventWouldRequireUserConsent) {
            answer = automationAnswer(ask: true)
            note = "asked-"
        }
        if answer == noErr {
            switch sendGetURL(link.text, to: running.app.processIdentifier) {
            case .sent:
                let front = bringForward(running.app)
                log.record(link: link.summary, copy: running.copy.label, found: found, way: "1",
                           outcome: note + "sent-front-" + (front ? "yes" : "no"), picked: picked)
                return
            case .noAnswer:
                let front = bringForward(running.app)
                log.record(link: link.summary, copy: running.copy.label, found: found, way: "1",
                           outcome: note + "sent-no-answer-in-3s-front-" + (front ? "yes" : "no"),
                           picked: picked)
                return
            case .failed(let code):
                note += "way1-error-\(code)-"
            }
        } else {
            note += "way1-not-allowed-\(answer)-"
        }
        let problem = start(running.copy, [link])
        let front = bringForward(running.app)
        let result = problem.map { "failed-" + $0 } ?? "started-front-" + (front ? "yes" : "no")
        log.record(link: link.summary, copy: running.copy.label, found: found, way: "2",
                   outcome: note + result, picked: picked)
    }

    private func findRunning() -> (RunningBrave?, String) {
        if let live = tracker.newestLive() { return (live, "record") }
        let apps = DispatchQueue.main.sync { NSWorkspace.shared.runningApplications }
        let braves = apps.compactMap { RunningBrave.check($0) }
        guard let first = braves.first else { return (nil, "none-running") }
        if braves.count == 1 { return (first, "only-one-running") }
        let pids = Set(braves.map { $0.app.processIdentifier })
        if let front = frontmostProcess(among: pids),
           let match = braves.first(where: { $0.app.processIdentifier == front }) {
            return (match, "lsappinfo")
        }
        if let saved = readFirstLine(Folders.lastUsed),
           let match = braves.first(where: { $0.copy.appPath == saved }) {
            return (match, "saved-file")
        }
        return (first, "first-running")
    }

    private func startStopped(_ link: Link) {
        var choice: (BraveCopy, String)?
        if let saved = readFirstLine(Folders.lastUsed), let copy = BraveCopy.usable(saved) {
            choice = (copy, "saved-file")
        } else if let name = readFirstLine(Folders.defaultCopy), let copy = BraveCopy.named(name) {
            choice = (copy, "default-copy-file")
        } else if let copy = BraveCopy.usable(plainBravePath) {
            choice = (copy, "plain-brave")
        }
        guard let (copy, found) = choice else {
            log.record(link: link.summary, copy: "-", found: "none", way: "none",
                       outcome: "failed-no-brave-found", picked: "none")
            return
        }
        let problem = start(copy, [link])
        log.record(link: link.summary, copy: copy.label, found: found, way: "start",
                   outcome: problem.map { "failed-" + $0 } ?? "started", picked: "none")
    }

    private func start(_ copy: BraveCopy, _ links: [Link]) -> String? {
        let setup = NSWorkspace.OpenConfiguration()
        setup.createsNewApplicationInstance = true
        setup.allowsRunningApplicationSubstitution = false
        setup.activates = true
        setup.addsToRecentItems = false
        var arguments: [String] = []
        if let data = copy.dataPath { arguments.append("--user-data-dir=" + data) }
        arguments.append("--")
        arguments.append(contentsOf: links.map(\.text))
        setup.arguments = arguments
        let box = ProblemBox()
        let done = DispatchSemaphore(value: 0)
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: copy.appPath, isDirectory: true),
                                           configuration: setup) { _, error in
            if let error { box.text = "open-error-\((error as NSError).code)" }
            done.signal()
        }
        if done.wait(timeout: .now() + 15) == .timedOut { return "open-no-answer-in-15s" }
        return box.text
    }

    private func bringForward(_ app: NSRunningApplication) -> Bool {
        DispatchQueue.main.sync {
            NSApp.yieldActivation(to: app)
            return app.activate()
        }
    }
}

final class ProblemBox {
    var text: String?
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let router = Router()

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleGetURL(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL))
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil)
    }

    @objc func handleGetURL(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
        router.accept(event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue ?? "")
    }

    @objc func appActivated(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication else { return }
        router.noteActivation(app)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { router.accept(url.absoluteString) }
    }

    func application(_ application: NSApplication, continue userActivity: NSUserActivity,
                     restorationHandler: @escaping ([any NSUserActivityRestoring]) -> Void) -> Bool {
        guard userActivity.activityType == NSUserActivityTypeBrowsingWeb,
              let url = userActivity.webpageURL else { return false }
        router.accept(url.absoluteString)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

#if PREVIEW
final class PreviewBackdrop: NSView {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.underPageBackgroundColor.setFill()
        bounds.fill()
    }
}

func sampleTile(_ colour: NSColor) -> NSImage {
    NSImage(size: NSSize(width: 64, height: 64), flipped: false) { area in
        colour.setFill()
        NSBezierPath(roundedRect: area.insetBy(dx: 4, dy: 4), xRadius: 13, yRadius: 13).fill()
        return true
    }
}

@MainActor
func drawPreviews(to folder: String) -> Bool {
    let samples: [(String, NSColor, Bool)] = [
        ("Client A", NSColor(srgbRed: 0.80, green: 0.53, blue: 0.20, alpha: 1), false),
        ("Client B", NSColor(srgbRed: 0.72, green: 0.27, blue: 0.35, alpha: 1), false),
        ("Lab", NSColor(srgbRed: 0.33, green: 0.47, blue: 0.53, alpha: 1), false),
        ("Personal", NSColor(srgbRed: 0.20, green: 0.40, blue: 0.80, alpha: 1), false),
        ("Work", NSColor(srgbRed: 0.18, green: 0.55, blue: 0.34, alpha: 1), true)
    ]
    let items = samples.enumerated().map { index, sample in
        SwitcherItem(number: index + 1, name: sample.0, isDefault: sample.2,
                     icon: sampleTile(sample.1))
    }
    var allWritten = true
    let looks: [(String, NSAppearance.Name, Bool)] = [
        ("light", .aqua, false), ("dark", .darkAqua, false),
        ("light-paused", .aqua, true), ("dark-paused", .darkAqua, true)
    ]
    for (name, look, paused) in looks {
        let view = SwitcherView(items: items, defaultName: "Work", maxWidth: 1400)
        view.fraction = 0.5
        view.isPaused = paused
        let margin: CGFloat = 28
        let backdrop = PreviewBackdrop(frame: view.frame.insetBy(dx: -margin, dy: -margin)
            .offsetBy(dx: margin, dy: margin))
        view.setFrameOrigin(NSPoint(x: margin, y: margin))
        backdrop.addSubview(view)
        backdrop.appearance = NSAppearance(named: look)
        let size = backdrop.bounds.size
        guard let canvas = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
            allWritten = false
            continue
        }
        canvas.size = size
        backdrop.cacheDisplay(in: backdrop.bounds, to: canvas)
        let file = URL(fileURLWithPath: folder + "/switcher-" + name + ".png")
        guard let bytes = canvas.representation(using: .png, properties: [:]),
              (try? bytes.write(to: file)) != nil else {
            allWritten = false
            continue
        }
        print("wrote " + file.path + " \(canvas.pixelsWide)x\(canvas.pixelsHigh)")
    }
    return allWritten
}

guard CommandLine.arguments.count == 2 else {
    print("usage: router-preview <folder for the output>")
    exit(2)
}
MainActor.assumeIsolated {
    _ = NSApplication.shared
    exit(drawPreviews(to: CommandLine.arguments[1]) ? 0 : 1)
}
#else
MainActor.assumeIsolated {
    let delegate = AppDelegate()
    let application = NSApplication.shared
    application.delegate = delegate
    application.setActivationPolicy(.accessory)
    application.run()
}
#endif
