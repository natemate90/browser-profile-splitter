import Foundation

struct Output {
    let line: (String) -> Void
    let warning: (String) -> Void
    var downloadProgress: (Int, Int) -> Void = { _, _ in }
}
