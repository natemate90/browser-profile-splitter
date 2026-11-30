import Testing
@testable import LinkRouter

@Suite struct SwitcherQueueTests {
    private let work = BraveCopy(appPath: "/apps/Brave Work.app", dataPath: "/data/Work")
    private let personal = BraveCopy(appPath: "/apps/Brave Personal.app", dataPath: "/data/Personal")

    private func link(_ text: String) throws -> Link {
        try #require(Link("https://example.com/" + text))
    }

    @Test func onlyLinksWithTheSameChoicesShareASwitcher() throws {
        var queue = SwitcherQueue()
        queue.add(try link("1"), to: .only([work, personal]))
        let others: [LinkTarget] = [.usual, .only([work]), .only([personal, work])]
        for target in others {
            let joined = queue.join(try link("2"), to: target)
            #expect(!joined)
        }
        let joined = queue.join(try link("3"), to: .only([work, personal]))
        let target = queue.startChoosing()
        let links = queue.finishChoosing()
        #expect(joined && target == LinkTarget.only([work, personal]))
        #expect(links.map(\.text) == ["https://example.com/1", "https://example.com/3"])
    }

    @Test func switchersOpenOneAtATimeInTheOrderTheirFirstLinksArrived() throws {
        var queue = SwitcherQueue()
        let nothingYet = queue.startChoosing()
        queue.add(try link("1"), to: .usual)
        let first = queue.startChoosing()
        queue.add(try link("2"), to: .only([work, personal]))
        let whileOpen = queue.startChoosing()
        #expect(nothingYet == nil && first == LinkTarget.usual && whileOpen == nil)
        let closed = queue.finishChoosing()
        let second = queue.startChoosing()
        #expect(closed.map(\.text) == ["https://example.com/1"] && second == LinkTarget.only([work, personal]))
        let last = queue.finishChoosing()
        let afterwards = queue.startChoosing()
        #expect(last.map(\.text) == ["https://example.com/2"] && afterwards == nil)
    }
}
