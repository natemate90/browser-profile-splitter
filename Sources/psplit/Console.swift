import Foundation

final class Console {
    static let barWidth = 30

    private let showsProgress: Bool
    private let write: (String) -> Void
    private let writeWarning: (String) -> Void
    private var percentOnScreen: Int?

    init(showsProgress: Bool, write: @escaping (String) -> Void, writeWarning: @escaping (String) -> Void) {
        self.showsProgress = showsProgress
        self.write = write
        self.writeWarning = writeWarning
    }

    static var ofThisProcess: Console {
        Console(showsProgress: isatty(STDOUT_FILENO) == 1,
                write: { FileHandle.standardOutput.write(Data($0.utf8)) },
                writeWarning: { FileHandle.standardError.write(Data($0.utf8)) })
    }

    func line(_ text: String) {
        endProgressLine()
        write(text + "\n")
    }

    func warning(_ text: String) {
        endProgressLine()
        writeWarning(text + "\n")
    }

    func progress(_ bytes: Int, of total: Int) {
        guard showsProgress, total > 0 else { return }
        let percent = min(100, bytes * 100 / total)
        guard percent != percentOnScreen else { return }
        percentOnScreen = percent
        write("\r" + Console.bar(percent: percent))
        if percent == 100 { endProgressLine() }
    }

    static func bar(percent: Int) -> String {
        let filled = Console.barWidth * percent / 100
        let bar = String(repeating: "#", count: filled) + String(repeating: "-", count: Console.barWidth - filled)
        return "[\(bar)] \(percent)%"
    }

    private func endProgressLine() {
        guard percentOnScreen != nil else { return }
        percentOnScreen = nil
        write("\n")
    }
}
