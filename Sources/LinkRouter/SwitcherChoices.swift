import AppKit

struct SwitcherItem {
    let number: Int
    let name: String
    let isDefault: Bool
    let icon: NSImage?
}

struct SwitcherChoice: Equatable {
    let copy: BraveCopy
    let pid: pid_t?
}

enum SwitcherChoices {
    static let mostChoices = 9

    static func list(installed: [BraveCopy], running: [SwitcherChoice], fallback: SwitcherChoice) -> [SwitcherChoice] {
        func choice(_ copy: BraveCopy) -> SwitcherChoice {
            if copy.appPath == fallback.copy.appPath { return fallback }
            let match = running.first { $0.copy.appPath == copy.appPath }
            return SwitcherChoice(copy: copy, pid: match?.pid)
        }
        var choices = installed.prefix(mostChoices).map { choice($0) }
        if choices.count < mostChoices, let plain = running.first(where: { $0.copy.dataPath == nil }) {
            choices.append(choice(plain.copy))
        }
        if !choices.contains(where: { $0.copy.appPath == fallback.copy.appPath }) {
            if choices.count >= mostChoices { choices.removeLast(choices.count - (mostChoices - 1)) }
            choices.append(fallback)
        }
        return choices
    }

    static func items(showing choices: [SwitcherChoice], fallback: SwitcherChoice,
                      icon: (BraveCopy) -> NSImage?) -> [SwitcherItem] {
        choices.enumerated().map { index, entry in
            SwitcherItem(number: index + 1, name: entry.copy.shortName,
                         isDefault: entry.copy.appPath == fallback.copy.appPath,
                         icon: icon(entry.copy))
        }
    }
}
