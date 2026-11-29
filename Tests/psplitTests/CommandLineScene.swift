import Foundation
@testable import psplit
@testable import SplitterCore
@testable import SplitterTestSupport

final class CommandLineScene {
    let scene: ProfileScene
    var isAtTerminal = false
    var typed: [String] = []
    private(set) var standardOutput = ""
    private(set) var standardError = ""
    private(set) var updatesAsked: [Bool] = []

    init() throws {
        scene = try ProfileScene()
    }

    var locations: Locations { scene.locations }
    var mac: FakeLaunchdAndRouter { scene.system }
    var lines: [String] { standardOutput.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) }
    var questionsAsked: Int { standardError.components(separatedBy: "Type ").count - 1 }

    func remove() {
        scene.remove()
    }

    func run(_ arguments: String..., typing answers: [String] = []) -> Int32 {
        run(arguments, typing: answers)
    }

    func run(_ arguments: [String], typing answers: [String] = []) -> Int32 {
        typed = answers
        let console = Console(showsProgress: false, write: { self.standardOutput += $0 },
                              writeWarning: { self.standardError += $0 }, readTypedLine: isAtTerminal ? readTyped : nil)
        let mac = scene.mac
        let output = Output(sendingTo: console.show)
        let program = Program(console: console, programs: ShippedPrograms(shippedWith: scene.builtPsplit),
                              profiles: { Profiles(mac: mac, output: output) },
                              updates: { Updates(mac: mac, output: output) },
                              router: { RouterSetup(mac: mac, output: output) },
                              uninstall: { Uninstall(mac: mac, output: output) },
                              update: { self.updatesAsked.append($0); return 0 })
        return program.run(arguments)
    }

    func printed(_ line: String) -> Bool {
        lines.contains(line)
    }

    func count(ofLinesHolding text: String) -> Int {
        lines.filter { $0.contains(text) }.count
    }

    func stopped(because reason: String) -> Bool {
        standardError.hasSuffix("Stopped: \(reason)\n")
    }

    func forgetWhatWasPrinted() {
        standardOutput = ""
        standardError = ""
    }

    private func readTyped() -> String? {
        typed.isEmpty ? nil : typed.removeFirst()
    }
}
