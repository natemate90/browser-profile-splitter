import Foundation
import SplitterCore

struct RuleRows: Equatable {
    private(set) var all = [RuleRow()]

    var rules: [SiteRule] { all.compactMap(\.rule) }

    subscript(id: RuleRow.ID) -> RuleRow? {
        index(of: id).map { all[$0] }
    }

    func index(of id: RuleRow.ID) -> Int? {
        all.firstIndex { $0.id == id }
    }

    func canMoveUp(_ row: RuleRow) -> Bool {
        row.isStored && row.id != all.first?.id
    }

    func canMoveDown(_ row: RuleRow) -> Bool {
        row.isStored && row.id != all.last(where: \.isStored)?.id
    }

    mutating func change(_ id: RuleRow.ID, _ change: (inout RuleRow) -> Void) {
        guard let index = index(of: id) else { return }
        let wasStored = all[index].isStored
        change(&all[index])
        guard all[index].isStored, !wasStored else { return }
        if index == all.count - 1 { all.append(RuleRow()) }
        all = all.filter(\.isStored) + all.filter { !$0.isStored }
    }

    mutating func remove(_ id: RuleRow.ID) {
        if all.last?.id == id { all.append(RuleRow()) }
        all.removeAll { $0.id == id }
    }

    mutating func putBack(_ row: RuleRow, at position: Int) {
        all.insert(row, at: min(position, storedCount))
    }

    mutating func move(_ id: RuleRow.ID, before next: RuleRow.ID?) {
        guard let index = index(of: id), all[index].isStored, id != next else { return }
        let row = all.remove(at: index)
        let place = next.flatMap { self.index(of: $0) } ?? storedCount
        all.insert(row, at: min(place, storedCount))
    }

    mutating func move(_ id: RuleRow.ID, by step: Int) {
        let places = 0..<storedCount
        guard let index = index(of: id), places.contains(index), places.contains(index + step) else { return }
        all.swapAt(index, index + step)
    }

    mutating func show(_ stored: [SiteRule]) {
        guard stored != rules else { return }
        var known = Dictionary(grouping: all.filter(\.isStored).reversed()) { RuleRows.wording(of: $0.rule) }
        let shown = stored.map { known[RuleRows.wording(of: $0)]?.popLast() ?? RuleRow(rule: $0) }
        let kept = Set(shown.map(\.id))
        all = shown + all.filter { !kept.contains($0.id) }.compactMap(\.withoutItsRule)
    }

    private var storedCount: Int { all.lastIndex(where: \.isStored).map { $0 + 1 } ?? 0 }

    private static func wording(of rule: SiteRule?) -> [String] {
        guard let rule else { return [] }
        return [rule.site.text] + rule.profiles.map(\.text)
    }
}
