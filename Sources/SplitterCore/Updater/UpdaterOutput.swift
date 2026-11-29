import Foundation

struct UpdaterOutput {
    let line: (String) -> Void
    let warning: (String) -> Void
    let downloadProgress: (Int, Int) -> Void
}

struct UpdaterMessages {
    static let largestLogSize = 524_288

    let output: UpdaterOutput
    let log: LogFile?
    let now: () -> Date

    func say(_ text: String) {
        output.line(text)
        record(text)
    }

    func warn(_ text: String) {
        output.warning(text)
        record(text)
    }

    func record(_ text: String) {
        guard let log else { return }
        do {
            try log.write(PrintableText.cleaned(text), at: now())
        } catch {
            output.warning("Could not write to \(log.file.path): \(text)")
        }
    }
}
