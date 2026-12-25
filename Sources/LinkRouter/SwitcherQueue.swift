struct DirectLink {
    let link: Link
    let destination: Fallback?
}

struct SwitcherQueue {
    private struct Batch {
        let target: LinkTarget
        var links: [Link]
    }

    private var batches: [Batch] = []
    private var direct: [DirectLink] = []
    private(set) var isChoosing = false

    var linksBeingChosen: [Link] {
        isChoosing ? batches[0].links : []
    }

    mutating func join(_ link: Link, to target: LinkTarget) -> Bool {
        guard let index = batches.firstIndex(where: { $0.target == target }) else { return false }
        batches[index].links.append(link)
        return true
    }

    mutating func add(_ link: Link, to target: LinkTarget) {
        batches.append(Batch(target: target, links: [link]))
    }

    mutating func add(_ link: DirectLink) {
        direct.append(link)
    }

    mutating func startChoosing() -> LinkTarget? {
        guard !isChoosing, let first = batches.first else { return nil }
        isChoosing = true
        return first.target
    }

    mutating func finishChoosing() -> (links: [Link], direct: [DirectLink]) {
        defer { direct = [] }
        isChoosing = false
        return (batches.removeFirst().links, direct)
    }
}
