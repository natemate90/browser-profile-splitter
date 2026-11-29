enum Brave {
    static let bundleIdentifier = "com.brave.Browser"
    static let teamIdentifier = "KL8N8XSYF4"
    static let appFileName = "Brave Browser.app"

    static let developerIDRequirement = [
        "anchor apple generic",
        "identifier \"\(bundleIdentifier)\"",
        "certificate 1[field.1.2.840.113635.100.6.2.6] exists",
        "certificate leaf[field.1.2.840.113635.100.6.1.13] exists",
        "certificate leaf[subject.OU] = \"\(teamIdentifier)\"",
    ].joined(separator: " and ")
}
