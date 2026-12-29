import Foundation
import SplitterCore

struct ProfileWizard {
    struct Given {
        var name: ProfileName?
        var browser: Browser?
        var colour: IconColour?
        var label: IconLabel?
        var logo: String?
        var assumeYes: Bool
        var useExistingData = false
    }

    enum LogoChoice {
        case none
        case alreadyStored(URL)
        case new(Logo)

        var note: String {
            switch self {
            case .none: return "none"
            case .alreadyStored(let file): return "the file that is already at \(file.path)"
            case .new(let logo): return logo.note
            }
        }

        var isNone: Bool {
            if case .none = self { return true }
            return false
        }

        var newLogo: Logo? {
            if case .new(let logo) = self { return logo }
            return nil
        }
    }

    let profiles: Profiles
    let console: Console

    func request(from given: Given) throws -> NewProfile {
        let name = try name(given)
        try requireNoProfile(named: name, given)
        let browser = try browser(given)
        let colour = try colour(given)
        let logo = try logo(for: name, given)
        let label = try label(for: name, given, askingWhen: logo.isNone)
        showPlan(for: name, browser, colour: colour, logo: logo, label: label, usingExistingData: given.useExistingData)
        try confirm(given)
        return NewProfile(name: name, browser: browser, colour: colour, label: label, newLogo: logo.newLogo,
                          usesExistingData: given.useExistingData)
    }

    private func requireNoProfile(named name: ProfileName, _ given: Given) throws {
        if !given.useExistingData, let kept = try profiles.dataKeptWithoutProfile(named: name) {
            throw TerminalStop("the data folder of \"\(name.text)\" still exists: \(kept.path). "
                + "Add --use-existing-data to set the profile up around it, or choose another name. Nothing was changed.")
        }
        try profiles.requireNoProfile(named: name, usingExistingData: given.useExistingData)
    }

    private func asksOptionalQuestions(_ given: Given) -> Bool {
        console.isAtTerminal && !given.assumeYes
    }

    private func answer(to question: String) throws -> String {
        guard let answer = console.answer(to: question) else {
            throw TerminalStop("there was no answer. Nothing was changed.")
        }
        return answer
    }

    private func name(_ given: Given) throws -> ProfileName {
        if let name = given.name { return name }
        guard console.isAtTerminal else {
            throw TerminalStop("give the name. There is no terminal to ask at.")
        }
        console.line("This sets up one browser profile as its own app.")
        while true {
            if let name = ProfileName(try answer(to: "Profile name, for example Work: ")) { return name }
            console.line("The \(ProfileName.rule)")
        }
    }

    private func browser(_ given: Given) throws -> Browser {
        let offered = try profiles.browsersToChoose()
        if let browser = given.browser {
            guard offered.contains(browser) else {
                throw TerminalStop("\(browser.name) cannot be used. \(browser.howToGetIt) Nothing was changed.")
            }
            return browser
        }
        guard offered.count > 1, asksOptionalQuestions(given) else { return .brave }
        while true {
            let typed = try answer(to: "Browser, brave or chrome. Press Enter for brave: ")
            if typed.isEmpty { return .brave }
            if let browser = Browser(rawValue: typed.lowercased()), offered.contains(browser) { return browser }
            console.line("Type brave or chrome.")
        }
    }

    private func colour(_ given: Given) throws -> IconColour {
        if let colour = given.colour { return colour }
        guard console.isAtTerminal else {
            throw TerminalStop("give the colour with --colour. There is no terminal to ask at.")
        }
        while true {
            let typed = try answer(to: "Colour, for example #3366CC: ")
            if let colour = IconColour(typed.hasPrefix("#") ? typed : "#" + typed) {
                console.line("Colour: \(colour.text)")
                return colour
            }
            console.line("No valid colour yet. It must look like #3366CC.")
        }
    }

    private func logo(for name: ProfileName, _ given: Given) throws -> LogoChoice {
        if let stored = try profiles.storedLogo(of: name) {
            guard given.logo == nil else {
                throw TerminalStop("a logo for \"\(name.text)\" already exists: \(stored.path). "
                    + "Delete it, or leave out --logo.")
            }
            console.line("A logo for \"\(name.text)\" already exists and will be used: \(stored.path)")
            return .alreadyStored(stored)
        }
        if let source = given.logo { return try givenLogo(source) }
        return asksOptionalQuestions(given) ? try askedLogo() : .none
    }

    private func givenLogo(_ source: String) throws -> LogoChoice {
        guard !source.isEmpty else { return .none }
        do {
            return choice(after: try profiles.findLogo(source))
        } catch {
            throw TerminalStop("the logo \"\(source)\" cannot be used: \(error.localizedDescription)")
        }
    }

    private func askedLogo() throws -> LogoChoice {
        while true {
            let source = try answer(to: "Logo: a PNG or SVG file, or a website address. Press Enter for none: ")
            guard !source.isEmpty else { return .none }
            do {
                return choice(after: try profiles.findLogo(source))
            } catch {
                console.line("That cannot be used: \(error.localizedDescription)")
            }
        }
    }

    private func choice(after outcome: LogoSearchOutcome) -> LogoChoice {
        switch outcome {
        case .found(let logo):
            return .new(logo)
        case .nothingSuitable(let reason):
            console.line("No logo: \(reason) The label is used instead.")
            return .none
        }
    }

    private func label(for name: ProfileName, _ given: Given, askingWhen isShown: Bool) throws -> IconLabel {
        if let label = given.label { return label }
        let usual = IconLabel(startOf: name)
        guard isShown, asksOptionalQuestions(given) else { return usual }
        while true {
            let typed = try answer(to: "Label on the icon, 12 characters at most. Press Enter for \"\(usual.text)\": ")
            if typed.isEmpty { return usual }
            if let label = IconLabel(typed) { return label }
            console.line("The \(IconLabel.rule)")
        }
    }

    private func showPlan(for name: ProfileName, _ browser: Browser, colour: IconColour, logo: LogoChoice,
                          label: IconLabel, usingExistingData: Bool) {
        let data = profiles.dataFolder(of: name).path
        console.line("")
        console.line("This will be set up:")
        console.line("  Profile name: \(name.text)")
        console.line("  Browser: \(browser.name)")
        console.line("  App to start it: \(profiles.launcher(of: name, browser: browser).path)")
        console.line(usingExistingData
            ? "  Data folder, EXISTING data is used and nothing in it is changed: \(data)"
            : "  Data folder, new and empty: \(data)")
        console.line("  Colour: \(colour.text)")
        console.line("  Logo: \(logo.note)")
        console.line(logo.isNone ? "  Label: \(label.text)" : "  Label: not shown, the logo takes its place")
        console.line("")
    }

    private func confirm(_ given: Given) throws {
        if given.assumeYes { return }
        guard console.isAtTerminal else {
            throw TerminalStop("add --yes to run without questions. Nothing was changed.")
        }
        guard console.hears("yes", after: "Type yes to set it up, or anything else to stop: ") else {
            throw TerminalStop("you did not type yes. Nothing was changed.")
        }
    }
}
