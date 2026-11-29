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

func launcherProgramNextToThisProgram() -> URL {
    let thisProgram = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
    return thisProgram.resolvingSymlinksInPath().deletingLastPathComponent().appendingPathComponent("Launcher")
}

func profilesOfThisMac(shownOn console: Console) -> Profiles {
    Profiles(launcherProgram: launcherProgramNextToThisProgram(), showLine: console.line, showWarning: console.warning)
}

umask(0o077)
let console = Console.ofThisProcess
let program = Program(console: console, profiles: { profilesOfThisMac(shownOn: console) },
                      update: { update(checkOnly: $0, on: console) })
exit(program.run(Array(CommandLine.arguments.dropFirst())))
