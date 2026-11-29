import Foundation
import SplitterCore

func askToStopWhenSignalled(_ command: UpdateCommand) -> [DispatchSourceSignal] {
    [SIGINT, SIGTERM, SIGHUP].map { number in
        signal(number, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
        source.setEventHandler { command.requestStop(bySignal: number) }
        source.resume()
        return source
    }
}

func update(checkOnly: Bool, on console: Console) -> Int32 {
    let command = UpdateCommand(checkOnly: checkOnly, showLine: console.line, showWarning: console.warning,
                                showDownloadProgress: console.progress)
    let signals = askToStopWhenSignalled(command)
    defer { signals.forEach { $0.cancel() } }
    return command.run()
}

umask(0o077)
let console = Console.ofThisProcess
let programs = BuiltPrograms.ofThisProcess
let program = Program(
    console: console, programs: programs,
    profiles: { Profiles(launcherProgram: programs.launcher, showLine: console.line, showWarning: console.warning) },
    updates: { Updates() }, router: { RouterSetup() }, uninstall: { Uninstall() },
    update: { update(checkOnly: $0, on: console) })
exit(program.run(Array(CommandLine.arguments.dropFirst())))
