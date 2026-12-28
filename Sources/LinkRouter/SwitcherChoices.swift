import AppKit

struct SwitcherItem {
    let number: Int
    let name: String
    let isDefault: Bool
    let canHaveARule: Bool
    let icon: NSImage?
}

struct SwitcherChoice: Equatable {
    let copy: BraveCopy
    let pid: pid_t?
}

enum SwitcherChoices {
    static let mostChoices = 9

    static func list(installed: [BraveCopy], running: [SwitcherChoice], fallback: SwitcherChoice) -> [SwitcherChoice] {
        let plain = running.first { $0.copy.dataPath == nil }
        return only(installed + [plain?.copy].compactMap { $0 }, running: running, fallback: fallback)
    }

    static func only(_ copies: [BraveCopy], running: [SwitcherChoice], fallback: SwitcherChoice) -> [SwitcherChoice] {
        var choices = copies.prefix(mostChoices).map { copy -> SwitcherChoice in
            if copy.appPath == fallback.copy.appPath { return fallback }
            return SwitcherChoice(copy: copy, pid: running.first { $0.copy.appPath == copy.appPath }?.pid)
        }
        if !choices.contains(where: { $0.copy.appPath == fallback.copy.appPath }) {
            if choices.count >= mostChoices { choices.removeLast() }
            choices.append(fallback)
        }
        return choices
    }

    static func items(showing choices: [SwitcherChoice], fallback: SwitcherChoice,
                      icon: (BraveCopy) -> NSImage?) -> [SwitcherItem] {
        choices.enumerated().map { index, entry in
            SwitcherItem(number: index + 1, name: entry.copy.shortName,
                         isDefault: entry.copy.appPath == fallback.copy.appPath,
                         canHaveARule: entry.copy.profile != nil, icon: icon(entry.copy))
        }
    }
}
