import AppKit
import SplitterCore

final class SwitcherPanel: NSPanel {
    private let view: SwitcherView
    private let items: [SwitcherItem]
    private let sites: [SitePattern]
    private let answers: SwitcherAnswers
    private var countdown: SwitcherCountdown
    private var ticker: Timer?
    private var escapeKey: EscapeKey?
    private var began: TimeInterval = 0
    private var lastTick: TimeInterval = 0
    private var pointerAtStart = NSPoint.zero
    private var pointerMoved = false
    private var finished = false
    private var proofBegan: TimeInterval?

    init(items: [SwitcherItem], defaultName: String, sites: [SitePattern], seconds: Double,
         answers: SwitcherAnswers) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let area = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        view = SwitcherView(items: items, defaultName: defaultName, sites: sites.map(\.text),
                            maxWidth: area.width - 40)
        self.items = items
        self.sites = sites
        self.answers = answers
        countdown = SwitcherCountdown(seconds: seconds)
        let size = view.frame.size
        let frame = NSRect(x: (area.midX - size.width / 2).rounded(),
                           y: (area.midY - size.height / 2).rounded(),
                           width: size.width, height: size.height)
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        worksWhenModal = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        contentView = view
        view.onClick = { [weak self] index in self?.clicked(SwitcherPick(index: index, picked: "click")) }
        view.onCopy = { [weak self] in self?.clicked(SwitcherPick(index: nil, picked: "copy")) }
        view.onSite = { [weak self] index in self?.siteClicked(index) }
        view.onCoffee = { [weak self] in self?.clicked(SwitcherPick(index: nil, picked: "coffee")) }
    }

    override var canBecomeKey: Bool { true }

    override var canBecomeMain: Bool { false }

    func present() {
        began = ProcessInfo.processInfo.systemUptime
        lastTick = began
        pointerAtStart = NSEvent.mouseLocation
        orderFrontRegardless()
        makeKey()
        let timer = Timer(timeInterval: 1.0 / 60.0, target: self, selector: #selector(tick),
                          userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        let escape = EscapeKey { [weak self] in self?.take(SwitcherPick(index: nil, picked: "cancel")) }
        escape.listen()
        escapeKey = escape
    }

    private var acceptsClicks: Bool {
        began > 0 && ProcessInfo.processInfo.systemUptime - began >= NSEvent.doubleClickInterval
    }

    private func clicked(_ pick: SwitcherPick) {
        if acceptsClicks { take(pick) }
    }

    private func siteClicked(_ index: Int) {
        guard acceptsClicks, proofBegan == nil else { return }
        setTicked(view.tickedSite == index ? nil : index)
    }

    private func tickNextSite() {
        guard !sites.isEmpty else { return }
        let next = view.tickedSite.map { $0 + 1 } ?? 0
        setTicked(sites.indices.contains(next) ? next : nil)
    }

    private func setTicked(_ site: Int?) {
        view.tickedSite = site
        view.ruleWasRefused = false
        countdown.stop()
    }

    private func take(_ pick: SwitcherPick) {
        guard proofBegan == nil, !finished else { return }
        switch pick.picked {
        case "copy": beginProof()
        case "always": tickNextSite()
        case "cancel", "coffee": finish(nil, pick.picked)
        default: open(pick)
        }
    }

    private func open(_ pick: SwitcherPick) {
        guard let site = view.tickedSite else { return finish(pick.index, pick.picked) }
        let item = pick.index.map { items[$0] } ?? items.first(where: \.isDefault)
        guard item?.canHaveARule == true else { return NSSound.beep() }
        guard answers.always(pick.index, sites[site]) else {
            view.tickedSite = nil
            view.ruleWasRefused = true
            return
        }
        finish(pick.index, "always")
    }

    private func beginProof() {
        guard answers.copy() else { return }
        proofBegan = ProcessInfo.processInfo.systemUptime
        showProof(after: 0)
    }

    private func showProof(after elapsed: TimeInterval) {
        let proof = SwitcherProof(elapsed: elapsed,
                                  reducesMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        view.proof = proof
        if proof.isOver { finish(nil, "copy") }
    }

    private var pointerIsOver: Bool {
        let pointer = NSEvent.mouseLocation
        if !pointerMoved {
            pointerMoved = hypot(pointer.x - pointerAtStart.x, pointer.y - pointerAtStart.y) > 4
        }
        return pointerMoved && NSMouseInRect(pointer, frame, false)
    }

    @objc private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        if let proofBegan { return showProof(after: now - proofBegan) }
        let step = now - lastTick
        lastTick = now
        if pointerIsOver { countdown.stop() }
        countdown.pass(step)
        view.isStopped = countdown.isStopped
        view.fraction = CGFloat(countdown.fractionLeft)
        if countdown.isOver { finish(nil, "timeout") }
    }

    private func finish(_ index: Int?, _ picked: String) {
        guard !finished else { return }
        finished = true
        ticker?.invalidate()
        ticker = nil
        escapeKey?.stop()
        escapeKey = nil
        orderOut(nil)
        answers.done(index, picked)
    }

    override func keyDown(with event: NSEvent) {
        if let pick = pick(for: event) { take(pick) }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.type == .keyDown, let pick = pick(for: event) else { return super.performKeyEquivalent(with: event) }
        take(pick)
        return true
    }

    private func pick(for event: NSEvent) -> SwitcherPick? {
        SwitcherKey.pick(keyCode: event.keyCode, typed: event.charactersIgnoringModifiers,
                         isRepeat: event.isARepeat, modifiers: event.modifierFlags, numbers: items.map(\.number))
    }
}
