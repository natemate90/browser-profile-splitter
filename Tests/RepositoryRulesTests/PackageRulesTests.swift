import Foundation
import Testing

@Suite struct PackageRulesTests {
    private struct Resolved: Decodable {
        struct Pin: Decodable {
            struct State: Decodable {
                let version: String?
            }

            let location: String
            let state: State
        }

        let pins: [Pin]
    }

    private struct Requirement: Equatable {
        let location: String
        let version: String
    }

    @Test func theOnlyPackageIsPinnedExactlyAndResolvedToTheSameVersion() throws {
        let packageLines = Repository.lines(of: Repository.root.appendingPathComponent("Package.swift"))
            .filter { $0.text.contains(".package(") }
        let pinned = packageLines.compactMap { line in
            line.text.firstMatch(of: #/\.package\(url: "([^"]+)", exact: "([0-9]+\.[0-9]+\.[0-9]+)"\)/#)
                .map { Requirement(location: String($0.output.1), version: String($0.output.2)) }
        }
        #expect(packageLines.count == 1 && pinned.count == 1,
                "Package.swift must name exactly one package, as .package(url: \"…\", exact: \"x.y.z\").")

        let file = Repository.root.appendingPathComponent("Package.resolved")
        let resolved = try JSONDecoder().decode(Resolved.self, from: Data(contentsOf: file))
        let pins = resolved.pins.map { Requirement(location: $0.location, version: $0.state.version ?? "") }
        #expect(pins == pinned, "Package.resolved must pin the same package at the same version as Package.swift.")
    }
}
