import SplitterCore

struct RemovalTalk {
    static let anotherBrowserQuestion = "Type yes when another browser is the default: "

    let console: Console

    func list(_ title: String, _ lines: [String]) {
        guard !lines.isEmpty else { return }
        console.line("")
        console.line(title)
        lines.forEach { console.line("  \($0)") }
    }

    func hears(_ word: String, after question: String) -> Bool {
        guard console.isAtTerminal else {
            console.line("There is no terminal to ask at.")
            return false
        }
        return console.hears(word, after: question)
    }

    func hearsThatAnotherBrowserIsTheDefault() -> Bool {
        console.line("")
        console.line("The default browser could not be read.")
        console.line("Open System Settings, then Desktop & Dock.")
        console.line("\"Default web browser\" must name a browser other than Brave Link Router.")
        return hears("yes", after: RemovalTalk.anotherBrowserQuestion)
    }

    func report(_ item: RemovedItem) {
        switch item.outcome {
        case .alreadyGone:
            break
        case .changedSinceListed:
            console.line("Left alone, it changed since the list was made: \(item.place.path)")
        case .movedToTrash(let target):
            console.line("Moved to the Trash: \(item.place.path)")
            console.line("  It is now: \(target.path)")
        case .deletedForGood:
            console.line("Deleted for good, the Trash did not take it: \(item.place.path)")
        case .notRemoved:
            console.line("Could not remove: \(item.place.path)")
        }
    }
}
