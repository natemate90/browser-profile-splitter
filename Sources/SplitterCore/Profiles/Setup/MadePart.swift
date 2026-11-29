import Foundation

enum MadePart {
    case app(URL)
    case emptyDataFolder(URL)

    var place: URL {
        switch self {
        case .app(let place), .emptyDataFolder(let place): return place
        }
    }
}
