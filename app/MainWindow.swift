import AppKit
import UniformTypeIdentifiers

@MainActor
final class MainWindowController: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    let window: NSWindow
    private let runner = ScriptRunner()
    private var profiles: [Profile] = []
    private var sheet: NewProfileSheet?
    private var afterRun: (() -> Void)?

    private let table = NSTableView()
    private let toolsNotice = NSTextField(wrappingLabelWithString: "")
    private let listHint = NSTextField(labelWithString: "")
    private let openButton = NSButton(title: "Open", target: nil, action: nil)
    private let newButton = NSButton(title: "New profile…", target: nil, action: nil)
    private let uninstallButton = NSButton(title: "Uninstall…", target: nil, action: nil)
    private let fetchButton = NSButton(title: "Fetch or update Brave", target: nil, action: nil)
    private let dailyButton = NSButton(title: "Install daily updates", target: nil, action: nil)
    private let routerButton = NSButton(title: "Install link router", target: nil, action: nil)
    private let spinner = NSProgressIndicator()
    private let statusLabel = NSTextField(labelWithString: "Ready.")
    private let outputScroll = NSTextView.scrollableTextView()
    private let outputFont = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)

    var isBusy: Bool { runner.isRunning }

    override init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 640),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        super.init()
        window.isReleasedWhenClosed = false
        window.title = "Browser Profile Splitter"
        window.minSize = NSSize(width: 640, height: 520)
        window.delegate = self
        build()
        runner.onOutput = { [weak self] text in self?.append(text, .labelColor) }
        runner.onEnd = { [weak self] end in self?.ended(end) }
        window.center()
        window.setFrameAutosaveName("main")
        refresh()
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
    }

    private var output: NSTextView? {
        outputScroll.documentView as? NSTextView
    }

    private func wire(_ button: NSButton, _ action: Selector) {
        button.target = self
        button.action = action
        button.bezelStyle = .rounded
    }

    private func row(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.spacing = 8
        return stack
    }

    private func spacer() -> NSView {
        let view = NSView()
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return view
    }

    private func heading(_ text: String) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        return field
    }

    private func linkButton(_ title: String, _ action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.isBordered = false
        button.attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.linkColor
        ])
        return button
    }

    private func build() {
        wire(openButton, #selector(openProfile))
        wire(newButton, #selector(newProfile))
        wire(uninstallButton, #selector(showUninstall))
        wire(fetchButton, #selector(fetchBrave))
        wire(dailyButton, #selector(installDaily))
        wire(routerButton, #selector(installRouter))

        toolsNotice.stringValue = "The Xcode Command Line Tools are missing. The icon tool and the link router "
            + "are built on your Mac and need them. Run this in the Terminal app, then open this app again: "
            + "xcode-select --install"
        toolsNotice.textColor = .systemRed
        toolsNotice.isSelectable = true
        toolsNotice.isHidden = true

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("profile"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 30
        table.style = .inset
        table.allowsMultipleSelection = false
        table.allowsEmptySelection = true
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(openProfile)
        let tableScroll = NSScrollView()
        tableScroll.documentView = table
        tableScroll.hasVerticalScroller = true
        tableScroll.borderType = .bezelBorder

        listHint.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        listHint.textColor = .secondaryLabelColor

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        outputScroll.borderType = .bezelBorder
        if let output {
            output.isEditable = false
            output.isSelectable = true
            output.isRichText = false
            output.font = outputFont
            output.textContainerInset = NSSize(width: 6, height: 6)
            output.setAccessibilityLabel("Output of the script")
        }

        let disclaimer = NSTextField(labelWithString:
            "Unofficial. No warranty. Not affiliated with Brave Software, Inc.")
        disclaimer.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        disclaimer.textColor = .secondaryLabelColor
        disclaimer.lineBreakMode = .byTruncatingTail
        disclaimer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let profileRow = row([openButton, newButton, spacer(), uninstallButton])
        let setupRow = row([fetchButton, dailyButton, routerButton, spacer()])
        let statusRow = row([spinner, statusLabel])
        let footer = row([disclaimer, linkButton("Source and manual", #selector(openRepo)), spacer(),
                          linkButton("\u{2615} Buy me a coffee", #selector(openCoffee))])

        let stack = NSStackView(views: [
            toolsNotice, heading("Profiles"), tableScroll, listHint, profileRow,
            heading("Setup"), setupRow, heading("Output"), statusRow, outputScroll, footer
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 12, right: 16)
        stack.setCustomSpacing(16, after: profileRow)
        stack.setCustomSpacing(16, after: setupRow)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.addSubview(stack)
        window.contentView = content
        var rules = [
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            tableScroll.heightAnchor.constraint(equalToConstant: 132),
            outputScroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 160)
        ]
        for view in [toolsNotice, tableScroll, profileRow, setupRow, statusRow, outputScroll, footer] {
            rules.append(view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32))
        }
        NSLayoutConstraint.activate(rules)
        outputScroll.setContentHuggingPriority(.defaultLow, for: .vertical)
    }

    func refresh() {
        let chosen = table.selectedRow >= 0 && table.selectedRow < profiles.count
            ? profiles[table.selectedRow].name : nil
        profiles = Profile.installed()
        table.reloadData()
        if let chosen, let index = profiles.firstIndex(where: { $0.name == chosen }) {
            table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        }
        listHint.stringValue = profiles.isEmpty
            ? "No profiles yet. Fetch Brave first, then choose New profile."
            : "Double-click a profile to open it."
        if !isBusy {
            toolsNotice.isHidden = commandLineToolsInstalled()
        }
        updateButtons()
    }

    private func updateButtons() {
        let free = !isBusy
        openButton.isEnabled = free && table.selectedRow >= 0
        for button in [newButton, uninstallButton, fetchButton, dailyButton, routerButton] {
            button.isEnabled = free
        }
    }

    private var selectedProfile: Profile? {
        let index = table.selectedRow
        return index >= 0 && index < profiles.count ? profiles[index] : nil
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        profiles.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row >= 0, row < profiles.count else { return nil }
        let profile = profiles[row]
        let id = NSUserInterfaceItemIdentifier("profile-cell")
        let cell = tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView ?? makeCell(id)
        cell.textField?.stringValue = profile.title
        cell.imageView?.image = icon(for: profile)
        return cell
    }

    private func makeCell(_ id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = id
        let picture = NSImageView()
        picture.imageScaling = .scaleProportionallyUpOrDown
        picture.translatesAutoresizingMaskIntoConstraints = false
        let text = NSTextField(labelWithString: "")
        text.lineBreakMode = .byTruncatingTail
        text.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(picture)
        cell.addSubview(text)
        cell.imageView = picture
        cell.textField = text
        NSLayoutConstraint.activate([
            picture.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            picture.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            picture.widthAnchor.constraint(equalToConstant: 22),
            picture.heightAnchor.constraint(equalToConstant: 22),
            text.leadingAnchor.constraint(equalTo: picture.trailingAnchor, constant: 8),
            text.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -4),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    private func icon(for profile: Profile) -> NSImage {
        let image: NSImage
        if FileManager.default.fileExists(atPath: profile.launcherPath) {
            image = NSWorkspace.shared.icon(forFile: profile.launcherPath)
        } else {
            image = NSWorkspace.shared.icon(for: .applicationBundle)
        }
        image.size = NSSize(width: 22, height: 22)
        return image
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateButtons()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard isBusy else { return true }
        tell("A script is still running.", "Wait until it has ended. Then close the window.")
        return false
    }

    private func tell(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: "OK")
        alert.beginSheetModal(for: window)
    }

    private func append(_ text: String, _ colour: NSColor) {
        guard let output, let storage = output.textStorage else { return }
        storage.append(NSAttributedString(string: text, attributes: [
            .font: outputFont,
            .foregroundColor: colour
        ]))
        output.scrollToEndOfDocument(nil)
    }

    private func setStatus(_ text: String, _ colour: NSColor) {
        statusLabel.stringValue = text
        statusLabel.textColor = colour
    }

    private func toolsReady() -> Bool {
        let ready = commandLineToolsInstalled()
        toolsNotice.isHidden = ready
        if !ready {
            tell("The Xcode Command Line Tools are missing.",
                 "The icon tool and the link router are built on your Mac. Run this in the Terminal app, "
                 + "then try again:\n\nxcode-select --install")
        }
        return ready
    }

    private func start(_ script: String, after: (() -> Void)? = nil,
                       arguments: (URL) throws -> [String] = { _ in [] }) {
        guard !isBusy else { return }
        do {
            try Stage.prepare(from: Bundle.main.resourceURL, to: Stage.folder)
            let file = Stage.folder.appendingPathComponent(script)
            guard FileManager.default.isReadableFile(atPath: file.path) else {
                throw StageProblem(text: "The script \(script) is missing from the app.")
            }
            let list = try arguments(Stage.folder)
            if let storage = output?.textStorage, storage.length > 0 {
                append("\n", .labelColor)
            }
            append("Running " + script + "\n", .secondaryLabelColor)
            try runner.run(script: file, arguments: list, folder: Stage.folder)
        } catch {
            setStatus("Could not start " + script + ".", .systemRed)
            append("Could not start " + script + ": " + error.localizedDescription + "\n", .systemRed)
            updateButtons()
            return
        }
        afterRun = after
        spinner.startAnimation(nil)
        if script == "brave-profile-update.sh" {
            append("If this seems stuck, look for a message box that waits for your OK. "
                   + "It can sit behind other windows.\n", .secondaryLabelColor)
        }
        setStatus("Running " + script + ". This can take a few minutes.", .labelColor)
        updateButtons()
    }

    private func ended(_ end: ScriptEnd) {
        spinner.stopAnimation(nil)
        let worked: Bool
        switch end {
        case .code(0):
            worked = true
            setStatus("Ended with code 0. It worked.", .systemGreen)
            append("Ended with code 0. It worked.\n", .systemGreen)
        case .code(let code):
            worked = false
            setStatus("Failed with code \(code). Read the output below.", .systemRed)
            append("Failed with code \(code).\n", .systemRed)
        case .signal(let number):
            worked = false
            setStatus("Failed. The script was stopped by signal \(number).", .systemRed)
            append("Failed. The script was stopped by signal \(number).\n", .systemRed)
        }
        let next = afterRun
        afterRun = nil
        refresh()
        if worked { next?() }
    }

    @objc private func openProfile() {
        guard !isBusy, let profile = selectedProfile else { return }
        let launcher = profile.launcherPath
        guard isRealFolder(launcher) else {
            tell("The app for this profile is missing.",
                 "It should be at ~/Applications/" + profile.title + ".app.")
            return
        }
        let setup = NSWorkspace.OpenConfiguration()
        setup.activates = true
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: launcher, isDirectory: true),
                                           configuration: setup) { _, error in
            guard let error else { return }
            let text = error.localizedDescription
            DispatchQueue.main.async {
                self.tell("The profile could not be opened.", text)
            }
        }
    }

    @objc private func newProfile() {
        guard !isBusy, sheet == nil, toolsReady() else { return }
        let made = NewProfileSheet { [weak self] request in
            self?.sheet = nil
            guard let request else { return }
            self?.create(request)
        }
        sheet = made
        window.beginSheet(made.panel)
    }

    private func create(_ request: NewProfileRequest) {
        guard isValidProfileName(request.name), isValidColour(request.colour),
              request.label.map(isValidLabel) ?? true else {
            tell("The profile was not created.", "The name, the colour or the label is not valid.")
            return
        }
        start("brave-profile-new.sh", arguments: { folder in
            var list = ["--name", request.name, "--colour", request.colour]
            if let label = request.label {
                list += ["--label", label]
            }
            if let logo = request.logo {
                let copy = folder.appendingPathComponent("chosen-logo.png")
                try Data(contentsOf: logo).write(to: copy)
                list += ["--logo", copy.path]
            }
            return list + ["--yes"]
        })
    }

    @objc private func fetchBrave() {
        start("brave-profile-update.sh")
    }

    @objc private func installDaily() {
        start("brave-profile-update-install.sh")
    }

    @objc private func installRouter() {
        guard toolsReady() else { return }
        start("router/install.sh", after: { [weak self] in
            self?.tell("The link router is installed.",
                       "One step is left for you.\n\n"
                       + "1. Quit System Settings if it is open, then open it again.\n"
                       + "2. Go to Desktop & Dock, then \"Default web browser\".\n"
                       + "3. Choose \"Brave Link Router\" and confirm the dialog.")
        })
    }

    @objc private func showUninstall() {
        guard !isBusy else { return }
        guard !Stage.isTranslocated, let resources = Bundle.main.resourcePath else {
            tell("Move the app first.",
                 "Uninstall is done with a command in the Terminal app. The command needs the app in a "
                 + "fixed place. Quit this app, drag it to the Applications folder and open it from there.")
            return
        }
        let everything = "/bin/bash " + shellQuoted(resources + "/brave-profile-uninstall-all.sh")
        var one: String?
        if let profile = selectedProfile {
            one = "/bin/bash " + shellQuoted(resources + "/brave-profile-remove.sh") + " "
                + shellQuoted(profile.name)
        }
        var lines = "Remove everything:\n" + everything
        if let one, let profile = selectedProfile {
            lines = "Remove only " + profile.title + ":\n" + one + "\n\n" + lines
        }
        let commands = NSTextField(wrappingLabelWithString: lines)
        commands.font = outputFont
        commands.isSelectable = true
        commands.preferredMaxLayoutWidth = 520
        commands.frame = NSRect(origin: .zero, size: commands.sizeThatFits(NSSize(width: 520, height: 2000)))

        let alert = NSAlert()
        alert.messageText = "Uninstall is done in the Terminal app"
        alert.informativeText = "The removal scripts list what they will remove. Then they ask you to type "
            + "a word. That needs a terminal, so this app does not remove anything itself.\n\n"
            + "Copy a command, paste it into the Terminal app and press Return. Add --dry-run at the end "
            + "to see the list only. Profile data is kept unless you add --delete-data.\n\n"
            + "To remove one profile, select it in the list first. This app itself is not removed. "
            + "Drag it to the Trash."
        alert.accessoryView = commands
        if one != nil {
            alert.addButton(withTitle: "Copy the command for this profile")
        }
        alert.addButton(withTitle: "Copy the command for everything")
        alert.addButton(withTitle: "Close")
        alert.beginSheetModal(for: window) { answer in
            let board = NSPasteboard.general
            if let one, answer == .alertFirstButtonReturn {
                board.clearContents()
                board.setString(one, forType: .string)
            } else if answer == (one == nil ? .alertFirstButtonReturn : .alertSecondButtonReturn) {
                board.clearContents()
                board.setString(everything, forType: .string)
            }
        }
    }

    @objc private func openRepo() {
        if let address = URL(string: repoAddress) { NSWorkspace.shared.open(address) }
    }

    @objc private func openCoffee() {
        if let address = URL(string: coffeeAddress) { NSWorkspace.shared.open(address) }
    }
}
