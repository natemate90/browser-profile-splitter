import AppKit

struct SwitcherPick: Equatable {
    let index: Int?
    let picked: String
}

enum SwitcherKey {
    static let digitKeys: [UInt16: Int] = [
        18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9,
        83: 1, 84: 2, 85: 3, 86: 4, 87: 5, 88: 6, 89: 7, 91: 8, 92: 9
    ]

    static let copyKey: UInt16 = 8
    static let alwaysLetter = "a"

    static func pick(keyCode: UInt16, typed: String?, isRepeat: Bool, modifiers: NSEvent.ModifierFlags,
                     numbers: [Int]) -> SwitcherPick? {
        let held = modifiers.intersection([.command, .control, .option])
        guard !isRepeat, held.isEmpty || (keyCode == copyKey && held == .command) else { return nil }
        switch keyCode {
        case copyKey:
            return SwitcherPick(index: nil, picked: "copy")
        case 36, 76, 49:
            return SwitcherPick(index: nil, picked: "enter")
        case 53:
            return SwitcherPick(index: nil, picked: "cancel")
        default:
            if typed?.lowercased() == alwaysLetter { return SwitcherPick(index: nil, picked: "always") }
            var digit = digitKeys[keyCode]
            if digit == nil, let typed, typed.count == 1, let value = Int(typed), value >= 1 {
                digit = value
            }
            guard let digit, let index = numbers.firstIndex(of: digit) else { return nil }
            return SwitcherPick(index: index, picked: "number")
        }
    }
}
