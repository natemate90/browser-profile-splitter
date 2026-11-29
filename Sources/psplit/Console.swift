import Foundation
import SplitterCore

final class Console {
    static let barWidth = 30

    private let showsProgress: Bool
    private let write: (String) -> Void
    private let writeWarning: (String) -> Void
    private let readTypedLine: (() -> String?)?
    private var percentOnScreen: Int?

    init(showsProgress: Bool, write: @escaping (String) -> Void, writeWarning: @escaping (String) -> Void,
         readTypedLine: (() -> String?)? = nil) {
        self.showsProgress = showsProgress
        self.write = write
        self.writeWarning = writeWarning
        self.readTypedLine = readTypedLine
    }

    static var ofThisProcess: Console {
        Console(showsProgress: isatty(STDOUT_FILENO) == 1,
                write: { FileHandle.standardOutput.write(Data($0.utf8)) },
                writeWarning: { FileHandle.standardError.write(Data($0.utf8)) },
                readTypedLine: isatty(STDIN_FILENO) == 1 ? { readLine(strippingNewline: true) } : nil)
    }

    var isAtTerminal: Bool { readTypedLine != nil }

    func answer(to question: String) -> String? {
        guard let readTypedLine else { return nil }
        endProgressLine()
        writeWarning(question)
        return readTypedLine()?.trimmingCharacters(in: .whitespaces)
    }

    func hears(_ word: String, after question: String) -> Bool {
        answer(to: question) == word
    }

    func line(_ text: String) {
        endProgressLine()
        write(text + "\n")
    }

    func warning(_ text: String) {
        endProgressLine()
        writeWarning(text + "\n")
    }

    func show(_ message: OperationMessage) {
        switch message {
        case .note(let text): line(text)
        case .warning(let text): warning(text)
        case .downloaded(let bytes, let total): progress(bytes, of: total)
        }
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
