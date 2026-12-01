import Foundation

enum RuleLayout {
    static let iconSize: CGFloat = 24
    static let buttonSize: CGFloat = 30
    static let spacing: CGFloat = 8
    static let mostButtonsInALine = 5

    private static let shortestList: CGFloat = 120
    private static let tallestList: CGFloat = 400

    static func columns(for profiles: Int) -> Int {
        min(max(profiles, 1), mostButtonsInALine)
    }

    static func buttonsWidth(for profiles: Int) -> CGFloat {
        length(of: columns(for: profiles))
    }

    static func listHeight(rows: Int, profiles: Int) -> CGFloat {
        let lines = (max(profiles, 1) + mostButtonsInALine - 1) / mostButtonsInALine
        let rowHeight = length(of: lines) + 2 * spacing
        return min(max(CGFloat(rows) * rowHeight + spacing, shortestList), tallestList)
    }

    private static func length(of buttons: Int) -> CGFloat {
        CGFloat(buttons) * (buttonSize + spacing) - spacing
    }
}
