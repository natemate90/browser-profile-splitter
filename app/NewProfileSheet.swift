import AppKit
import UniformTypeIdentifiers

struct NewProfileRequest {
    let name: String
    let colour: String
    let label: String?
    let logo: URL?
}

@MainActor
final class NewProfileSheet: NSObject {
    let panel: NSPanel
    private let nameField = NSTextField()
    private let colourWell = NSColorWell()
    private let labelField = NSTextField()
    private let logoName = NSTextField(labelWithString: "None")
    private let clearButton = NSButton(title: "Remove", target: nil, action: nil)
    private let problem = NSTextField(wrappingLabelWithString: "")
    private var logo: URL?
    private let done: (NewProfileRequest?) -> Void

    init(done: @escaping (NewProfileRequest?) -> Void) {
        self.done = done
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 300),
                        styleMask: [.titled], backing: .buffered, defer: false)
        super.init()
        panel.isReleasedWhenClosed = false
        panel.title = "New profile"
        build()
    }

    private func caption(_ text: String) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.alignment = .right
        return field
    }

    private func build() {
        nameField.placeholderString = "For example Work"
        labelField.placeholderString = "Optional. The start of the name is used."
        colourWell.color = colour(fromHex: firstColour) ?? .systemBlue
        logoName.textColor = .secondaryLabelColor
        logoName.lineBreakMode = .byTruncatingMiddle
        logoName.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        problem.textColor = .systemRed
        problem.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)

        let chooseButton = NSButton(title: "Choose PNG…", target: self, action: #selector(chooseLogo))
        clearButton.target = self
        clearButton.action = #selector(clearLogo)
        clearButton.isHidden = true
        let logoRow = NSStackView(views: [chooseButton, logoName, clearButton])
        logoRow.orientation = .horizontal
        logoRow.spacing = 8

        let grid = NSGridView(views: [
            [caption("Name:"), nameField],
            [caption("Colour:"), colourWell],
            [caption("Label on the icon:"), labelField],
            [caption("Logo:"), logoRow]
        ])
        grid.rowSpacing = 10
        grid.columnSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        grid.row(at: 1).rowAlignment = .none
        grid.row(at: 1).yPlacement = .center
        grid.cell(for: colourWell)?.xPlacement = .leading

        let note = NSTextField(wrappingLabelWithString:
            "The profile starts with an empty data folder. A logo takes the place of the label. "
            + "Check that you may use the logo.")
        note.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor

        let cancelButton = NSButton(title: "Cancel", target: self, action: #selector(cancel))
        cancelButton.keyEquivalent = "\u{1B}"
        let createButton = NSButton(title: "Create", target: self, action: #selector(create))
        createButton.keyEquivalent = "\r"
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let buttons = NSStackView(views: [spacer, cancelButton, createButton])
        buttons.orientation = .horizontal
        buttons.spacing = 8

        let stack = NSStackView(views: [grid, note, problem, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.addSubview(stack)
        panel.contentView = content
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(equalToConstant: 460),
            colourWell.widthAnchor.constraint(equalToConstant: 52),
            colourWell.heightAnchor.constraint(equalToConstant: 26),
            nameField.widthAnchor.constraint(greaterThanOrEqualToConstant: 240),
            grid.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
            note.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
            problem.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
            problem.heightAnchor.constraint(greaterThanOrEqualToConstant: 42),
            buttons.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40)
        ])
        panel.initialFirstResponder = nameField
    }

    @objc private func chooseLogo() {
        let open = NSOpenPanel()
        open.canChooseFiles = true
        open.canChooseDirectories = false
        open.allowsMultipleSelection = false
        open.allowedContentTypes = [.png]
        open.message = "Choose a PNG picture for the icon."
        guard open.runModal() == .OK, let file = open.url else { return }
        logo = file
        logoName.stringValue = file.lastPathComponent
        clearButton.isHidden = false
    }

    @objc private func clearLogo() {
        logo = nil
        logoName.stringValue = "None"
        clearButton.isHidden = true
    }

    private func show(_ text: String) {
        problem.stringValue = text
    }

    @objc private func create() {
        let name = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = labelField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidProfileName(name) else {
            show("The name may only hold letters, digits, spaces and dashes, 31 characters at most. "
                + "It must start with a letter or a digit.")
            return
        }
        guard !Profile.exists(name) else {
            show("A profile named \"\(name)\" already exists. Choose another name.")
            return
        }
        guard label.isEmpty || isValidLabel(label) else {
            show("The label may only hold letters, digits, spaces and dashes, 12 characters at most. "
                + "It must start with a letter or a digit.")
            return
        }
        guard let colour = hexText(colourWell.color) else {
            show("That colour cannot be used. Choose another one.")
            return
        }
        if let logo {
            guard logo.isFileURL, logo.pathExtension.lowercased() == "png",
                  FileManager.default.isReadableFile(atPath: logo.path) else {
                show("The logo must be a PNG file that can be read.")
                return
            }
        }
        close(NewProfileRequest(name: name, colour: colour, label: label.isEmpty ? nil : label, logo: logo))
    }

    @objc private func cancel() {
        close(nil)
    }

    private func close(_ request: NewProfileRequest?) {
        colourWell.deactivate()
        if NSColorPanel.sharedColorPanelExists {
            NSColorPanel.shared.orderOut(nil)
        }
        panel.sheetParent?.endSheet(panel)
        done(request)
    }
}
