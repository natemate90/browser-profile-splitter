enum Pane: CaseIterable, Identifiable {
    case profiles
    case links
    case updates
    case advanced

    var id: Pane { self }

    var title: String {
        switch self {
        case .profiles: return "Profiles"
        case .links: return "Links"
        case .updates: return "Updates"
        case .advanced: return "Advanced"
        }
    }

    var symbol: String {
        switch self {
        case .profiles: return "person.2"
        case .links: return "link"
        case .updates: return "arrow.triangle.2.circlepath"
        case .advanced: return "gearshape.2"
        }
    }
}
