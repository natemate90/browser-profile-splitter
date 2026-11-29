import Foundation
import SplitterCore

umask(0o077)
let console = Console.ofThisProcess
let programs = ShippedPrograms.ofThisProcess
let program = Program(
    console: console, programs: programs,
    profiles: { Profiles(messages: console.show) }, updates: { Updates(messages: console.show) },
    router: { RouterSetup(messages: console.show) }, uninstall: { Uninstall(messages: console.show) },
    update: { UpdateRunner().run(checkOnly: $0, on: console) })
exit(program.run(Array(CommandLine.arguments.dropFirst())))
